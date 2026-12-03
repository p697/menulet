import assert from 'node:assert/strict';
import { JSDOM } from 'jsdom';
import { dashboardHTML } from '../src/dashboard.ts';
const fixture={actor:'owner@example.com',month:'2026-10',now:'2026-10-11T10:00:00Z',model:'gpt-6.1-terra',providerBudgetCapUsd:100,state:{version:1,settings:{enabled:true,deviceDailyLimit:20,dailyLimit:5000,monthlyLimit:50000,monthlyBudgetUsd:100,alertPercentages:[50,80,95],alertEmail:'owner@example.com',failureAlertCount:5,trafficAlertPerMinute:100},provider:{creditUsd:199.78,expiresAt:'2026-11-07T00:00:00Z',verifiedAt:'2026-10-11T10:00:00Z',workspaceBudgetUsd:100,note:''}},metrics:{month:{calls:2,input_tokens:2000,output_tokens:600},today:{calls:2},stats:{cost:500,success:1,failed:1,samples:2,latency:10000,legacy:0},pending:0,days:[{day:'2026-10-11',calls:2,success:1,failed:1,rejected:0,cost:500,samples:2,latency:10000}],errors:[{code:'model_unavailable',count:1}]},alerts:[{subject:'测试',state:'sent',at:'2026-10-11T10:00:00Z',recipient:'owner@example.com',attempts:1}],history:[{at:'2026-10-11',actor:'owner@example.com',action:'settings',detail:'<img src=x onerror=alert(1)>'}]};
const dom=new JSDOM(dashboardHTML('test-nonce',32000),{url:'https://admin.menulet.app',runScripts:'outside-only'});
const {window}=dom,document=window.document;
const calls=[];let stale=false;
window.fetch=async(url,options={})=>{
  calls.push({url,options});
  if(options.method==='POST') {
    if(stale)return Response.json({error:'settings_changed'},{status:409});
    const body=JSON.parse(options.body);
    if(url.endsWith('settings')){fixture.state.settings=body.value;fixture.state.version++;}
    return Response.json({queued:true});
  }
  return Response.json(fixture);
};
const tick=()=>new Promise(resolve=>setImmediate(resolve));
window.eval(document.querySelector('script').textContent);await tick();
assert.equal(document.getElementById('success').textContent,'50.0%');
assert.equal(document.getElementById('cost').textContent,'$0.0005');
assert.match(document.getElementById('latency').textContent,/5.00/);
assert.equal(document.querySelectorAll('img').length,0,'audit must render untrusted strings as text');
assert.equal(document.getElementById('alertEmail').readOnly,true);
assert.match(document.getElementById('providerInfo').textContent,/199.78/);
assert.equal(document.getElementById('monthRemaining').textContent,'本月剩余 49,998 次');
document.getElementById('dailyLimit').value='4000';
document.getElementById('settingsForm').dispatchEvent(new window.Event('submit',{cancelable:true}));await tick();
const mutation=calls.find(c=>c.options.method==='POST');
assert.equal(JSON.parse(mutation.options.body).value.dailyLimit,4000);
assert.equal(mutation.options.headers['X-Menulet-Admin'],'1');
assert.match(document.getElementById('message').textContent,/保存/);
document.getElementById('toggle').click();await tick();
assert.equal(fixture.state.settings.enabled,false);
assert.equal(document.getElementById('status').textContent,'云端识酒已暂停');
stale=true;document.getElementById('settingsForm').dispatchEvent(new window.Event('submit',{cancelable:true}));await tick();
assert.match(document.getElementById('message').textContent,/其他操作更新/);
assert.equal(document.querySelector('button').disabled,false,'errors must release the action lock');
dom.window.close();console.log('后台 DOM 验证通过：概览、设置保存、暂停恢复状态、冲突提示、文本安全。');
