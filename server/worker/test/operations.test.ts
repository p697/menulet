import { env, SELF, runInDurableObject, runDurableObjectAlarm, evictDurableObject } from 'cloudflare:test';
import { describe, it, expect, vi, afterEach } from 'vitest';
import { generateKeyPair, exportJWK, SignJWT } from 'jose';
import { defaultSettings, MAX_CALL_MICRO_USD, tokenCost } from '../src/control';
const s=()=>defaultSettings(env);
const budget=()=>env.BUDGETS.getByName('ops-'+crypto.randomUUID());
const control=()=>env.CONTROL.getByName('ops-'+crypto.randomUUID());
afterEach(()=>vi.unstubAllGlobals());

describe('atomic operational budgets',()=>{
  it('preserves Claude reservations and settles them at their original rate after migration',async()=>{
    const b=budget();await b.reserve('old',s());
    await runInDurableObject(b,(_i,state)=>{
      state.storage.sql.exec('UPDATE stats SET cost=3000');
      state.storage.sql.exec('UPDATE days SET cost=3000');
      state.storage.sql.exec('ALTER TABLE requests DROP COLUMN reserved');
      state.storage.sql.exec('ALTER TABLE requests DROP COLUMN model');
      state.storage.sql.exec("DELETE FROM migrations WHERE name='provider_reservation_v3'");
    });
    await evictDurableObject(b);
    await b.finish('old',true,'ok',10,{input:1000,output:300});
    expect((await b.dashboard()).stats.cost).toBe(250);
    await b.reserve('new',s());await b.finish('new',true,'ok',10,{input:1000,output:300});
    expect((await b.dashboard()).stats.cost).toBe(250+tokenCost(1000,300));
  });

  it('caps a concurrent day independently from the month',async()=>{
    const b=budget();const settings={...s(),dailyLimit:10,monthlyLimit:1000};
    const results=await Promise.all(Array.from({length:30},()=>b.reserve(crypto.randomUUID(),settings)));
    expect(results.filter(r=>r.ok)).toHaveLength(10);
    const view=await b.dashboard();expect(view.month.calls).toBe(10);expect(view.stats.cost).toBe(10*MAX_CALL_MICRO_USD);
  });
  it('caps money before paid I/O; ambiguous failures keep their reservation',async()=>{
    const b=budget(),settings={...s(),monthlyBudgetUsd:1,dailyLimit:1000};
    await Promise.all(Array.from({length:400},()=>b.reserve(crypto.randomUUID(),settings)));
    expect((await b.usage()).calls).toBe(31);expect((await b.dashboard()).stats.cost).toBe(992000);
    expect((await b.reserve('more',settings)).ok).toBe(false);
    const c=budget();await c.reserve('timeout',s());await c.finish('timeout',false,'model_unavailable',1000,null);
    expect((await c.dashboard()).stats.cost).toBe(MAX_CALL_MICRO_USD);
  });
  it('settles known usage once, including billed malformed output',async()=>{
    const b=budget();await b.reserve('a',s());await b.finish('a',false,'invalid_model_result',4500,{input:1000,output:300});
    await b.finish('a',true,'ok',1,{input:0,output:0});
    const d=await b.dashboard();expect(d.stats.cost).toBe(tokenCost(1000,300));expect(d.stats.failed).toBe(1);expect(d.stats.success).toBe(0);expect(d.stats.latency).toBe(4500);
    expect(d.month.input_tokens).toBe(1000);expect(d.today.failed).toBe(1);
  });
  it('does not reset legacy month counters on migration or restart',async()=>{
    const b=budget();await b.usage();
    await runInDurableObject(b,(_instance,state)=>{
      state.storage.sql.exec('UPDATE budget SET calls=21,input_tokens=10000,output_tokens=2000 WHERE id=1');
      state.storage.sql.exec('DELETE FROM stats');state.storage.sql.exec("DELETE FROM migrations WHERE name='legacy_daily_v2'");
    });
    await evictDurableObject(b);
    const d=await b.dashboard();expect(d.month.calls).toBe(21);expect(d.month.input_tokens).toBe(10000);expect(d.stats.legacy).toBe(21);expect(d.stats.cost).toBe(21*3000);expect(d.stats.samples).toBe(0);expect(d.today.calls).toBe(21);
  });
  it('rolls over UTC days, preserves monthly totals, and never accepts the same reservation twice',async()=>{
    const b=budget();await b.reserve('old',s());
    await runInDurableObject(b,(_i,state)=>state.storage.sql.exec('UPDATE days SET day=\'2000-01-01\'').toArray());
    expect((await b.reserve('new',{...s(),dailyLimit:1})).ok).toBe(true);
    expect((await b.reserve('new',s())).code).toBe('duplicate_request');expect((await b.usage()).calls).toBe(2);
  });
  it('recovers orphaned calls without refunding and deduplicates threshold alerts',async()=>{
    const b=budget();const settings={...s(),monthlyLimit:2};
    await b.reserve('a',settings);await b.reserve('b',settings);
    await runInDurableObject(b,(_i,state)=>state.storage.sql.exec('UPDATE requests SET at=0').toArray());
    await runDurableObjectAlarm(b);
    const view=await b.dashboard();expect(view.pending).toBe(0);expect(view.stats.failed).toBe(2);expect(view.stats.cost).toBe(2*MAX_CALL_MICRO_USD);
    const rows=await runInDurableObject(b,(_i,state)=>state.storage.sql.exec('SELECT * FROM alert_outbox').toArray());
    expect(rows.filter(r=>String(r.id).includes('月度识别次数-50'))).toHaveLength(1);
    expect(rows.filter(r=>String(r.id).includes('月度识别次数-100'))).toHaveLength(1);
  });
});

describe('persistent settings and alert delivery',()=>{
  it('clears the old provider balance once without resetting settings or new snapshots',async()=>{
    const c=control();const state=await c.state();
    await c.update(state.version,{...state.settings,dailyLimit:123},env.ADMIN_EMAIL,'settings');
    await runInDurableObject(c,(_i,storage)=>{
      const row=storage.storage.sql.exec<{value:string}>('SELECT value FROM control').one();
      const old=JSON.parse(row.value);old.provider={creditUsd:200};
      storage.storage.sql.exec('UPDATE control SET value=?',JSON.stringify(old));
      storage.storage.sql.exec("DELETE FROM migrations WHERE name='openai_provider_v1'");
    });
    await evictDurableObject(c);const migrated=await c.state();
    expect(migrated.provider).toBeNull();expect(migrated.settings.dailyLimit).toBe(123);
    await c.update(migrated.version,{creditUsd:10,expiresAt:'2027-01-01',workspace:'Menulet',workspaceBudgetUsd:100,note:''},env.ADMIN_EMAIL,'provider');
    await evictDurableObject(c);expect((await c.state()).provider?.creditUsd).toBe(10);
  });

  it('validates safety caps, recipient, thresholds, optimistic version and audit',async()=>{
    const c=control();const before=await c.state();
    const after=await c.update(before.version,{...s(),enabled:false},env.ADMIN_EMAIL,'settings');expect(after.ok && after.state.settings.enabled).toBe(false);
    expect(await c.update(before.version,s(),env.ADMIN_EMAIL,'settings')).toMatchObject({ok:false,status:409});
    for(const bad of [{...s(),monthlyBudgetUsd:101},{...s(),alertEmail:'attacker@example.org'},{...s(),alertPercentages:[80,50]}]) expect(await c.update(after.ok?after.state.version:0,bad,env.ADMIN_EMAIL,'settings')).toMatchObject({ok:false,status:400});
    expect((await c.history())).toHaveLength(1);expect((await c.history())[0].actor).toBe(env.ADMIN_EMAIL);
  });
  it('persists and deduplicates alerts, retries at most six times and records failure',async()=>{
    const c=control();await c.enqueue({id:'threshold',subject:'test',text:'test'});await c.enqueue({id:'threshold',subject:'test',text:'test'});
    expect(await c.alerts()).toHaveLength(1);
    for(let i=0;i<8;i++) {
      await runInDurableObject(c,async(instance,state)=>{
        const delivery=vi.fn().mockRejectedValue(new Error('not delivered'));
        const replacement={...env,EMAIL:{send:delivery}} as unknown as Env;
        // Instantiate against the same persisted state, with a test-only email binding.
        const {VisionControl}=await import('../src/control');
        state.storage.sql.exec('UPDATE alerts SET next_at=0');
        await new VisionControl(state,replacement).alarm();
      });
    }
    const a=(await c.alerts())[0];expect(a.state).toBe('failed');expect(a.attempts).toBe(6);
  });
  it('records successful email acceptance and throttles manual tests',async()=>{
    const c=control();await c.testEmail(env.ADMIN_EMAIL);expect(await c.testEmail(env.ADMIN_EMAIL)).toEqual({queued:false,error:'test_email_limit'});
    await runInDurableObject(c,async(_i,state)=>{
      const {VisionControl}=await import('../src/control');const send=vi.fn().mockResolvedValue({messageId:'test-receipt'});
      await new VisionControl(state,{...env,EMAIL:{send}} as unknown as Env).alarm();
      expect(send).toHaveBeenCalledTimes(1);expect(send.mock.calls[0][0].to).toBe(env.ADMIN_EMAIL);
    });
    expect((await c.alerts())[0].state).toBe('sent');expect((await c.alerts())[0].message_id).toBe('test-receipt');
  });
});

const pair=await generateKeyPair('RS256');
const publicKey={...await exportJWK(pair.publicKey),kid:'owner-test',alg:'RS256',use:'sig'};
const issuer='https://'+env.ACCESS_TEAM_DOMAIN;
async function jwt(overrides:Record<string,unknown>={}) {return new SignJWT({email:env.ADMIN_EMAIL,type:'app',...overrides}).setProtectedHeader({alg:'RS256',kid:'owner-test'}).setSubject('owner').setIssuedAt().setIssuer(issuer).setAudience(env.ACCESS_AUD).setExpirationTime('1h').sign(pair.privateKey);}
async function request(path:string,options:{token?:string;host?:string;body?:unknown;origin?:string}={}) {
  return SELF.fetch('https://'+(options.host||'admin.menulet.app')+path,{method:options.body?'POST':'GET',headers:{...(options.token?{'Cf-Access-Jwt-Assertion':options.token}:{}),...(options.body?{'Origin':options.origin||'https://admin.menulet.app','Content-Type':'application/json','X-Menulet-Admin':'1'}:{})},body:options.body?JSON.stringify(options.body):undefined});
}
describe('admin authentication and request boundaries',()=>{
  it('fails closed without Access and on public API host, including spoofed headers',async()=>{
    expect((await request('/')).status).toBe(401);expect((await request('/admin/api/dashboard',{host:'api.menulet.app'})).status).toBe(404);
    expect((await request('/admin/api/dashboard',{token:'pretend.jwt.token'})).status).toBe(401);
    expect((await request('/v1/recognize')).status).toBe(401);
  });
  it('verifies the Access signature, audience, issuer, expiry and exact owner',async()=>{
    vi.stubGlobal('fetch',vi.fn(async(url:string)=>{expect(String(url)).toBe(issuer+'/cdn-cgi/access/certs');return Response.json({keys:[publicKey]});}));
    const token=await jwt();expect((await request('/admin/api/dashboard',{token})).status).toBe(200);
    const attacker=await generateKeyPair('RS256');
    const forged=await new SignJWT({email:env.ADMIN_EMAIL,type:'app'}).setProtectedHeader({alg:'RS256',kid:'owner-test'}).setSubject('owner').setIssuer(issuer).setAudience(env.ACCESS_AUD).setIssuedAt().setExpirationTime('1h').sign(attacker.privateKey);
    expect((await request('/',{token:forged})).status).toBe(401);
    expect((await request('/admin/api/dashboard',{token:await jwt({email:'outsider@example.com'})})).status).toBe(401);
    const wrongAudience=await new SignJWT({email:env.ADMIN_EMAIL}).setProtectedHeader({alg:'RS256',kid:'owner-test'}).setSubject('owner').setIssuer(issuer).setAudience('wrong').setIssuedAt().setExpirationTime('1h').sign(pair.privateKey);
    expect((await request('/',{token:wrongAudience})).status).toBe(401);
    const wrongIssuer=await new SignJWT({email:env.ADMIN_EMAIL}).setProtectedHeader({alg:'RS256',kid:'owner-test'}).setSubject('owner').setIssuer('https://evil.example').setAudience(env.ACCESS_AUD).setIssuedAt().setExpirationTime('1h').sign(pair.privateKey);
    expect((await request('/',{token:wrongIssuer})).status).toBe(401);
    const expired=await new SignJWT({email:env.ADMIN_EMAIL}).setProtectedHeader({alg:'RS256',kid:'owner-test'}).setSubject('owner').setIssuer(issuer).setAudience(env.ACCESS_AUD).setIssuedAt().setExpirationTime(1).sign(pair.privateKey);
    expect((await request('/',{token:expired})).status).toBe(401);
    const page=await request('/',{token});expect(page.headers.get('Content-Security-Policy')).toContain('frame-ancestors \'none\'');expect(page.headers.get('Cache-Control')).toBe('no-store');
    const html=await page.text();expect(html).not.toContain(env.OPENAI_API_KEY);expect(html).toContain('lang="zh-CN"');
  });
  it('requires same-origin mutations and refuses stale versions or unsafe limits',async()=>{
    vi.stubGlobal('fetch',vi.fn(async()=>Response.json({keys:[publicKey]})));
    const token=await jwt(),state=await env.CONTROL.getByName('menulet').state();
    expect((await request('/admin/api/settings',{token,origin:'https://evil.example',body:{version:state.version,value:s()}})).status).toBe(403);
    expect((await request('/admin/api/settings',{token,body:{version:state.version,value:{...s(),monthlyBudgetUsd:101}}})).status).toBe(400);
    const updated=await request('/admin/api/settings',{token,body:{version:state.version,value:s()}});expect(updated.status).toBe(200);
    expect((await request('/admin/api/settings',{token,body:{version:state.version,value:s()}})).status).toBe(409);
  });
});
