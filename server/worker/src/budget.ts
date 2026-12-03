import { MODEL } from './model';
import { DurableObject } from 'cloudflare:workers';
import { MAX_CALL_MICRO_USD, tokenCost, type Settings, type Alert } from './control';
import { HTTPError } from './protocol';
type Usage = {calls:number; input_tokens:number; output_tokens:number};
type Stats = {cost:number;success:number;failed:number;latency:number;samples:number;consecutive:number;legacy:number};
type Day = {day:string;calls:number;success:number;failed:number;rejected:number;cost:number;latency:number;samples:number};
export type ReserveResult = {ok:boolean;code:string};
export class VisionBudget extends DurableObject<Env> {
  constructor(ctx:DurableObjectState, env:Env) {
    super(ctx,env);
    const sql=ctx.storage.sql;
    // Preserve the original table and monthly counters across v1 upgrades.
    sql.exec('CREATE TABLE IF NOT EXISTS budget (id INTEGER PRIMARY KEY CHECK(id=1),calls INTEGER NOT NULL,input_tokens INTEGER NOT NULL,output_tokens INTEGER NOT NULL)');
    sql.exec('INSERT OR IGNORE INTO budget VALUES (1,0,0,0)');
    sql.exec('CREATE TABLE IF NOT EXISTS stats (id INTEGER PRIMARY KEY,cost INTEGER NOT NULL,success INTEGER NOT NULL,failed INTEGER NOT NULL,latency INTEGER NOT NULL,samples INTEGER NOT NULL,consecutive INTEGER NOT NULL,legacy INTEGER NOT NULL)');
    const old=this.usage();
    // Historical calls with no token usage might have billed. Keep a conservative allowance for them.
    sql.exec('INSERT OR IGNORE INTO stats VALUES (1,?,0,0,0,0,0,?)',Math.max(Math.ceil(old.input_tokens/10+old.output_tokens/2),old.calls*3000),old.calls);
    sql.exec('CREATE TABLE IF NOT EXISTS days (day TEXT PRIMARY KEY,calls INTEGER NOT NULL DEFAULT 0,success INTEGER NOT NULL DEFAULT 0,failed INTEGER NOT NULL DEFAULT 0,rejected INTEGER NOT NULL DEFAULT 0,cost INTEGER NOT NULL DEFAULT 0,latency INTEGER NOT NULL DEFAULT 0,samples INTEGER NOT NULL DEFAULT 0)');
    sql.exec('CREATE TABLE IF NOT EXISTS requests (id TEXT PRIMARY KEY,day TEXT NOT NULL,at INTEGER NOT NULL,state TEXT NOT NULL)');
    sql.exec('CREATE TABLE IF NOT EXISTS errors (code TEXT PRIMARY KEY,count INTEGER NOT NULL)');
    sql.exec('CREATE TABLE IF NOT EXISTS alert_outbox (id TEXT PRIMARY KEY,subject TEXT NOT NULL,body TEXT NOT NULL,forwarded INTEGER NOT NULL DEFAULT 0)');
    sql.exec('CREATE TABLE IF NOT EXISTS window (id INTEGER PRIMARY KEY,minute INTEGER NOT NULL,count INTEGER NOT NULL)');
    sql.exec('CREATE TABLE IF NOT EXISTS config (id INTEGER PRIMARY KEY,value TEXT NOT NULL)');
    sql.exec('CREATE TABLE IF NOT EXISTS migrations (name TEXT PRIMARY KEY)');
    if (!sql.exec("SELECT name FROM migrations WHERE name='provider_reservation_v3'").toArray().length) {
      ctx.storage.transactionSync(() => {
        sql.exec('ALTER TABLE requests ADD COLUMN reserved INTEGER NOT NULL DEFAULT 3000');
        sql.exec("ALTER TABLE requests ADD COLUMN model TEXT NOT NULL DEFAULT 'claude-haiku-5-5'");
        sql.exec("INSERT INTO migrations VALUES ('provider_reservation_v3')");
      });
    }
    const legacy=this.stats().legacy;
    if (legacy>0 && !sql.exec("SELECT name FROM migrations WHERE name='legacy_daily_v2'").toArray().length) {
      // v1 had no per-day ledger. Charge all legacy reservations conservatively to the upgrade day,
      // preventing a daily allowance reset; historical outcome and latency remain unknown.
      const day=new Date().toISOString().slice(0,10);
      ctx.storage.transactionSync(()=>{
        this.day(day);
        sql.exec('UPDATE days SET calls=calls+?,cost=cost+? WHERE day=?',legacy,legacy*3000,day);
        sql.exec("INSERT INTO migrations VALUES ('legacy_daily_v2')");
      });
    }
  }
  usage(): Usage { return this.ctx.storage.sql.exec<Usage>('SELECT calls,input_tokens,output_tokens FROM budget WHERE id=1').one(); }
  private stats():Stats {return this.ctx.storage.sql.exec<Stats>('SELECT * FROM stats WHERE id=1').one();}
  private day(day:string) {this.ctx.storage.sql.exec('INSERT OR IGNORE INTO days (day) VALUES (?)',day);}
  private alert(id:string, subject:string, body:string):void {
    this.ctx.storage.sql.exec('INSERT OR IGNORE INTO alert_outbox (id,subject,body) VALUES (?,?,?)',id,'小酒单 · '+subject,body+'\n后台：https://admin.menulet.app');
  }
  private thresholds(s:Settings, day:string) {
    const month=this.usage(), stats=this.stats();
    const daily=this.ctx.storage.sql.exec<Day>('SELECT * FROM days WHERE day=?',day).one();
    for (const [kind,used,limit,period] of [
      ['月度识别次数',month.calls,s.monthlyLimit,day.slice(0,7)],
      ['每日识别次数',daily.calls,s.dailyLimit,day],
      ['月度模型预算',stats.cost,s.monthlyBudgetUsd*1_000_000,day.slice(0,7)]
    ] as const) {
      for(const percent of [...s.alertPercentages,100]) if(used*100 >= limit*percent) {
        this.alert(`${period}-${kind}-${percent}`,`${kind}已达 ${percent}%`,`${kind}：${kind.includes('预算')?'$'+(used/1_000_000).toFixed(4)+' / $'+(limit/1_000_000):used+' / '+limit}。金额为 token 估算加未结算预留；100% 时阻止新增付费请求。`);
      }
    }
  }
  async reserve(id:string, s:Settings):Promise<ReserveResult> {
    const sql=this.ctx.storage.sql, day=new Date().toISOString().slice(0,10);
    sql.exec('INSERT OR REPLACE INTO config VALUES (1,?)',JSON.stringify(s));
    this.day(day);
    const u=this.usage(), st=this.stats(), d=sql.exec<Day>('SELECT * FROM days WHERE day=?',day).one();
    let code='ok';
    if (!s.enabled) code='cloud_disabled';
    else if (u.calls >= s.monthlyLimit || d.calls >= s.dailyLimit || st.cost+MAX_CALL_MICRO_USD > s.monthlyBudgetUsd*1_000_000) code='service_budget';
    else if (sql.exec('SELECT id FROM requests WHERE id=?',id).toArray().length) code='duplicate_request';
    if (code !== 'ok') {
      if (code==='service_budget' && st.cost+MAX_CALL_MICRO_USD>s.monthlyBudgetUsd*1_000_000) this.alert(day.slice(0,7)+'-月度模型预算-100','月度模型预算已停止新增请求','剩余预算不足以预留下一次识别。已阻止新增付费调用，请到后台检查。');
      this.thresholds(s,day); await this.schedule(); return {ok:false,code}; }
    // One synchronous transaction covers all caps, including simultaneous requests on different devices.
    this.ctx.storage.transactionSync(() => {
      sql.exec('UPDATE budget SET calls=calls+1 WHERE id=1');
      sql.exec('UPDATE stats SET cost=cost+? WHERE id=1',MAX_CALL_MICRO_USD);
      sql.exec('UPDATE days SET calls=calls+1,cost=cost+? WHERE day=?',MAX_CALL_MICRO_USD,day);
      sql.exec('INSERT INTO requests (id,day,at,state,reserved,model) VALUES (?,?,?,\'pending\',?,?)',id,day,Date.now(),MAX_CALL_MICRO_USD,MODEL);
      const minute=Math.floor(Date.now()/60_000), window=sql.exec<{minute:number;count:number}>('SELECT * FROM window WHERE id=1').toArray()[0];
      const count=window?.minute===minute ? window.count+1:1;
      sql.exec('INSERT OR REPLACE INTO window VALUES (1,?,?)',minute,count);
      if (count >= s.trafficAlertPerMinute) this.alert('traffic-'+day+'-'+Math.floor(Date.now()/3600000),'识别流量异常升高',`当前 UTC 分钟内已有 ${count} 次付费识别预留，请检查增长或异常调用。每小时最多一封。`);
      this.thresholds(s,day);
    });
    await this.schedule();
    return {ok:true,code:'ok'};
  }
  async finish(id:string, success:boolean, code:string, latency:number, usage:{input:number;output:number}|null):Promise<void> {
    const sql=this.ctx.storage.sql;
    const row=sql.exec<{day:string;state:string;reserved:number;model:string}>('SELECT day,state,reserved,model FROM requests WHERE id=?',id).toArray()[0];
    if (!row || row.state !== 'pending') return; // repeated completions cannot refund twice
    if (usage && (![usage.input,usage.output].every(v=>Number.isSafeInteger(v)&&v>=0))) throw new HTTPError(400,'invalid_usage');
    // Legacy rows expire after two days; remove the old-rate branch after that retention window.
    const cost=usage ? (row.model==='claude-haiku-5-5' ? Math.ceil(usage.input/10+usage.output/2) : tokenCost(usage.input,usage.output)) : row.reserved;
    const elapsed=Math.max(0,Math.min(120_000,Math.floor(latency)));
    this.ctx.storage.transactionSync(() => {
      sql.exec('UPDATE requests SET state=? WHERE id=?',success?'success':'failed',id);
      sql.exec('UPDATE stats SET cost=cost+?,success=success+?,failed=failed+?,latency=latency+?,samples=samples+1,consecutive=CASE WHEN ? THEN 0 ELSE consecutive+1 END WHERE id=1',cost-row.reserved,success?1:0,success?0:1,elapsed,success?1:0);
      sql.exec('UPDATE days SET cost=cost+?,success=success+?,failed=failed+?,latency=latency+?,samples=samples+1 WHERE day=?',cost-row.reserved,success?1:0,success?0:1,elapsed,row.day);
      if (usage) sql.exec('UPDATE budget SET input_tokens=input_tokens+?,output_tokens=output_tokens+? WHERE id=1',usage.input,usage.output);
      if (!success) this.error(code,row.day);
      const s=this.savedSettings();
      if (s) this.thresholds(s,row.day);
    });
    await this.schedule();
  }
  async rejected(code:string,s:Settings):Promise<void> {
    this.ctx.storage.sql.exec('INSERT OR REPLACE INTO config VALUES (1,?)',JSON.stringify(s));
    const day=new Date().toISOString().slice(0,10);
    this.day(day);
    this.ctx.storage.sql.exec('UPDATE days SET rejected=rejected+1 WHERE day=?',day);
    // Only authenticated model preflight failures contribute to the outage alarm.
    if (['model_unavailable','provider_credit_unavailable','provider_region_unavailable','provider_access_unavailable','service_unavailable'].includes(code)) {
      this.ctx.storage.sql.exec('UPDATE stats SET consecutive=consecutive+1 WHERE id=1');
      this.error(code,day);
    }
    await this.schedule();
  }
  private savedSettings():Settings|null { const value=this.ctx.storage.sql.exec<{value:string}>('SELECT value FROM config WHERE id=1').toArray()[0]; return value?JSON.parse(value.value):null; }
  private error(code:string,day:string) {
    const sql=this.ctx.storage.sql;
    // Codes come exclusively from our bounded protocol vocabulary, never model text or user data.
    sql.exec('INSERT INTO errors VALUES (?,1) ON CONFLICT(code) DO UPDATE SET count=count+1',code);
    const s=this.savedSettings();
    if(s && this.stats().consecutive >= s.failureAlertCount) this.alert('failures-'+day+'-'+Math.floor(Date.now()/3600000),'识别服务连续失败',`连续失败达到 ${s.failureAlertCount} 次，最近错误类型 ${code}。请检查 OpenAI 状态、余额和密钥。每小时最多一封。`);
    if(code==='provider_credit_unavailable') this.alert('provider-credit-'+day,'供应商余额或权限不可用','OpenAI 拒绝调用。请检查 API 赠额、项目限额与密钥权限。当天最多一封。');
  }
  dashboard() {
    const today=new Date().toISOString().slice(0,10);
    this.day(today);
    const stats=this.stats();
    return {month:this.usage(), stats, today:this.ctx.storage.sql.exec<Day>('SELECT * FROM days WHERE day=?',today).one(),
      days:this.ctx.storage.sql.exec<Day>('SELECT * FROM days ORDER BY day LIMIT 31').toArray(),
      errors:this.ctx.storage.sql.exec('SELECT * FROM errors ORDER BY count DESC LIMIT 10').toArray(),
      pending:this.ctx.storage.sql.exec<{count:number}>('SELECT COUNT(*) AS count FROM requests WHERE state=\'pending\'').one().count};
  }
  private async schedule() { const next=Date.now()+60_000,current=await this.ctx.storage.getAlarm(); if(current===null || current>next) await this.ctx.storage.setAlarm(next); }
  async alarm():Promise<void> {
    // Crash/timeouts keep their cost reservation. Mark unfinished requests after two minutes, without a refund.
    const stale=this.ctx.storage.sql.exec<{id:string}>('SELECT id FROM requests WHERE state=\'pending\' AND at<? LIMIT 100',Date.now()-120_000).toArray();
    for(const row of stale) await this.finish(row.id,false,'completion_unknown',120_000,null);
    const alerts=this.ctx.storage.sql.exec<{id:string;subject:string;body:string}>('SELECT * FROM alert_outbox WHERE forwarded=0 LIMIT 20').toArray();
    for(const alert of alerts) {
      try {
        await this.env.CONTROL.getByName('menulet').enqueue({id:alert.id,subject:alert.subject,text:alert.body} satisfies Alert);
        this.ctx.storage.sql.exec('UPDATE alert_outbox SET forwarded=1 WHERE id=?',alert.id);
      } catch { break; }
    }
    this.ctx.storage.sql.exec('DELETE FROM requests WHERE state!=\'pending\' AND at<?',Date.now()-2*86400000);
    const remaining=this.ctx.storage.sql.exec<{count:number}>('SELECT COUNT(*) AS count FROM alert_outbox WHERE forwarded=0').one().count;
    const pending=this.ctx.storage.sql.exec<{count:number}>('SELECT COUNT(*) AS count FROM requests WHERE state=\'pending\'').one().count;
    if(remaining || pending) await this.schedule(); else await this.ctx.storage.deleteAlarm();
  }
}
