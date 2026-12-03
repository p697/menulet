import { createRemoteJWKSet, jwtVerify } from 'jose';
import { HTTPError, boundedBody, parseJSON } from './protocol';
import { MODEL, MAX_CALL_MICRO_USD, validateProvider, validateSettings } from './control';
import { dashboardHTML } from './dashboard';
const ORIGIN='https://admin.menulet.app';
const jwks=new Map<string,ReturnType<typeof createRemoteJWKSet>>();
export async function adminIdentity(request:Request, env:Env):Promise<string> {
  const token=request.headers.get('Cf-Access-Jwt-Assertion');
  if(!token || token.length>16000 || !/^[a-z0-9-]+\.cloudflareaccess\.com$/.test(env.ACCESS_TEAM_DOMAIN) || !/^[a-f0-9]{64}$/.test(env.ACCESS_AUD)) throw new HTTPError(401,'admin_unauthorized');
  const issuer='https://'+env.ACCESS_TEAM_DOMAIN;
  let keys=jwks.get(issuer);
  if(!keys) {keys=createRemoteJWKSet(new URL(issuer+'/cdn-cgi/access/certs'),{timeoutDuration:5000});jwks.set(issuer,keys);}
  try {
    const {payload}=await jwtVerify(token,keys,{issuer,audience:env.ACCESS_AUD,algorithms:['RS256'],requiredClaims:['exp','iat','email','sub']});
    if(payload.email!==env.ADMIN_EMAIL || payload.type==='service') throw new Error('owner');
    return payload.email as string;
  } catch {throw new HTTPError(401,'admin_unauthorized');}
}
function json(value:unknown,status=200) {return Response.json(value,{status,headers:{'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer'}});}
export async function admin(request:Request,env:Env):Promise<Response> {
  try {
    const url=new URL(request.url);
    if(url.origin!==ORIGIN) return json({error:'not_found'},404);
    const actor=await adminIdentity(request,env);
    const control=env.CONTROL.getByName('menulet');
    if(request.method==='GET' && url.pathname==='/') {
      const nonce=crypto.randomUUID().replaceAll('-','');
      return new Response(dashboardHTML(nonce, MAX_CALL_MICRO_USD),{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff','X-Frame-Options':'DENY','Referrer-Policy':'no-referrer',
        'Content-Security-Policy':`default-src 'none'; script-src 'nonce-${nonce}'; style-src 'nonce-${nonce}'; connect-src 'self'; img-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'`}});
    }
    if(request.method==='GET' && url.pathname==='/admin/api/dashboard') {
      const current=new Date().toISOString().slice(0,7), month=url.searchParams.get('month')||current;
      const earliest=new Date();earliest.setUTCMonth(earliest.getUTCMonth()-11,1);
      if(!/^20\d{2}-(0[1-9]|1[0-2])$/.test(month) || month>current || month<earliest.toISOString().slice(0,7)) throw new HTTPError(400,'invalid_month');
      const [state,metrics,history,alerts]=await Promise.all([control.state(),env.BUDGETS.getByName(month).dashboard(),control.history(),control.alerts()]);
      if(month!==current) metrics.today=(await env.BUDGETS.getByName(current).dashboard()).today;
      return json({actor,month,now:new Date().toISOString(),model:MODEL,state,metrics,history,alerts,providerBudgetCapUsd:Number(env.PROVIDER_BUDGET_CAP_USD)});
    }
    if(!['/admin/api/settings','/admin/api/provider','/admin/api/test-email'].includes(url.pathname)) return json({error:'not_found'},404);
    if(request.method!=='POST') throw new HTTPError(405,'method_not_allowed');
    if(request.headers.get('Origin')!==ORIGIN || request.headers.get('X-Menulet-Admin')!=='1') throw new HTTPError(403,'admin_csrf');
    if(request.headers.get('Content-Type')?.split(';')[0]!=='application/json') throw new HTTPError(415,'unsupported_media_type');
    const body=parseJSON(await boundedBody(request,8000));
    if(url.pathname==='/admin/api/test-email') {const result=await control.testEmail(actor);return json(result,result.queued?200:429);}
    const kind=url.pathname.endsWith('settings')?'settings':'provider';
    if(!Number.isSafeInteger(body.version) || Number(body.version)<1) throw new HTTPError(400,'invalid_version');
    const value=kind==='settings'?validateSettings(body.value,env):validateProvider(body.value,Number(env.PROVIDER_BUDGET_CAP_USD));
    const result=await control.update(Number(body.version),value,actor,kind);
    return result.ok?json(result.state):json({error:result.error},result.status);
  } catch(error) {
    return json({error:error instanceof HTTPError?error.code:'admin_unavailable'},error instanceof HTTPError?error.status:503);
  }
}
