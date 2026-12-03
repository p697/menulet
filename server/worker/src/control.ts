import { DurableObject } from 'cloudflare:workers';
import { HTTPError, object } from './protocol';
export { MODEL, MAX_CALL_MICRO_USD, tokenCost } from './model';
export type Settings = {
  enabled: boolean; deviceDailyLimit: number; dailyLimit: number; monthlyLimit: number;
  monthlyBudgetUsd: number; alertPercentages: number[]; alertEmail: string;
  failureAlertCount: number; trafficAlertPerMinute: number;
};
export type ProviderSnapshot = {
  provider?: 'openai'; creditUsd: number; expiresAt: string; verifiedAt: string; workspace: string;
  workspaceBudgetUsd: number; note: string;
};
export type ControlState = { version: number; settings: Settings; provider: ProviderSnapshot | null };
export type Alert = { id: string; subject: string; text: string };
export function defaultSettings(env: Env): Settings {
  return { enabled: true, deviceDailyLimit: Number(env.DEVICE_DAILY_LIMIT), dailyLimit: Number(env.DAILY_REQUEST_LIMIT),
    monthlyLimit: Number(env.MONTHLY_REQUEST_LIMIT), monthlyBudgetUsd: Number(env.MONTHLY_BUDGET_USD),
    alertPercentages: [50,80,95], alertEmail: env.ADMIN_EMAIL, failureAlertCount: 5, trafficAlertPerMinute: 100 };
}
export function validateSettings(value: unknown, env: Env): Settings {
  const s = object(value);
  const number = (key: string, min: number, max: number) => {
    const value = s[key];
    if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < min || value > max) throw new HTTPError(400, 'invalid_'+key);
    return value;
  };
  if (typeof s.enabled !== 'boolean') throw new HTTPError(400,'invalid_enabled');
  // Sending is restricted to the authenticated account owner; no public mail relay or arbitrary recipient.
  if (s.alertEmail !== env.ADMIN_EMAIL) throw new HTTPError(400,'unsupported_alert_email');
  if (!Array.isArray(s.alertPercentages) || !s.alertPercentages.length || s.alertPercentages.length > 5 ||
      s.alertPercentages.some(v => typeof v !== 'number' || !Number.isInteger(v) || v < 1 || v >= 100) ||
      s.alertPercentages.some((v,i,a) => i > 0 && v <= a[i-1])) throw new HTTPError(400,'invalid_alert_percentages');
  const allowed = Object.keys(defaultSettings(env));
  if (Object.keys(s).some(k => !allowed.includes(k))) throw new HTTPError(400,'unknown_setting');
  return { enabled: s.enabled, deviceDailyLimit: number('deviceDailyLimit',1,100), dailyLimit: number('dailyLimit',1,50_000),
    monthlyLimit: number('monthlyLimit',1,500_000), monthlyBudgetUsd: number('monthlyBudgetUsd',1,Number(env.PROVIDER_BUDGET_CAP_USD)),
    alertPercentages: s.alertPercentages as number[], alertEmail: s.alertEmail as string,
    failureAlertCount: number('failureAlertCount',2,100), trafficAlertPerMinute: number('trafficAlertPerMinute',10,1000) };
}
export function validateProvider(value: unknown, cap: number): ProviderSnapshot {
  const p = object(value);
  if (typeof p.creditUsd !== 'number' || !Number.isFinite(p.creditUsd) || p.creditUsd < 0 || p.creditUsd > 100_000 ||
      typeof p.workspaceBudgetUsd !== 'number' || p.workspaceBudgetUsd !== cap ||
      typeof p.workspace !== 'string' || !p.workspace || p.workspace.length > 100 ||
      typeof p.note !== 'string' || p.note.length > 500 ||
      typeof p.expiresAt !== 'string' || !Number.isFinite(Date.parse(p.expiresAt))) throw new HTTPError(400,'invalid_provider_snapshot');
  return { provider:'openai', creditUsd:p.creditUsd, workspaceBudgetUsd:p.workspaceBudgetUsd, workspace:p.workspace, note:p.note,
    expiresAt:new Date(p.expiresAt).toISOString(), verifiedAt:new Date().toISOString() };
}
export class VisionControl extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx,env);
    ctx.storage.sql.exec('CREATE TABLE IF NOT EXISTS control (id INTEGER PRIMARY KEY, value TEXT NOT NULL)');
    ctx.storage.sql.exec('CREATE TABLE IF NOT EXISTS audit (id INTEGER PRIMARY KEY AUTOINCREMENT, at TEXT NOT NULL, actor TEXT NOT NULL, action TEXT NOT NULL, detail TEXT NOT NULL)');
    ctx.storage.sql.exec('CREATE TABLE IF NOT EXISTS alerts (id TEXT PRIMARY KEY, at TEXT NOT NULL, subject TEXT NOT NULL, body TEXT NOT NULL, recipient TEXT NOT NULL, attempts INTEGER NOT NULL DEFAULT 0, next_at INTEGER NOT NULL, state TEXT NOT NULL DEFAULT \'pending\', message_id TEXT)');
    ctx.storage.sql.exec('INSERT OR IGNORE INTO control VALUES (1,?)',JSON.stringify({version:1,settings:defaultSettings(env),provider:null}));
    // One-time migration: the old Claude balance is not an OpenAI balance. Preserve settings/audit.
    ctx.storage.sql.exec('CREATE TABLE IF NOT EXISTS migrations (name TEXT PRIMARY KEY)');
    if (!ctx.storage.sql.exec("SELECT name FROM migrations WHERE name='openai_provider_v1'").toArray().length) {
      ctx.storage.transactionSync(() => {
        const state = this.state(); state.provider = null; state.version++;
        ctx.storage.sql.exec('UPDATE control SET value=? WHERE id=1', JSON.stringify(state));
        ctx.storage.sql.exec("INSERT INTO migrations VALUES ('openai_provider_v1')");
      });
    }
  }
  state(): ControlState { return JSON.parse(this.ctx.storage.sql.exec<{value:string}>('SELECT value FROM control WHERE id=1').one().value); }
  update(version: number, value: unknown, actor: string, kind: 'settings' | 'provider'): {ok:true;state:ControlState}|{ok:false;status:number;error:string} {
    try {
    const current=this.state();
    if (current.version !== version) throw new HTTPError(409,'settings_changed');
    if (kind === 'settings') current.settings=validateSettings(value,this.env);
    else current.provider=validateProvider(value,Number(this.env.PROVIDER_BUDGET_CAP_USD));
    current.version++;
    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec('UPDATE control SET value=? WHERE id=1',JSON.stringify(current));
      this.ctx.storage.sql.exec('INSERT INTO audit (at,actor,action,detail) VALUES (?,?,?,?)',new Date().toISOString(),actor,kind,JSON.stringify(kind==='settings'?current.settings:current.provider));
      this.ctx.storage.sql.exec('DELETE FROM audit WHERE id NOT IN (SELECT id FROM audit ORDER BY id DESC LIMIT 200)');
    });
    return {ok:true,state:current};
    } catch(error) {if(error instanceof HTTPError) return {ok:false,status:error.status,error:error.code};throw error;}
  }
  history() { return this.ctx.storage.sql.exec('SELECT at,actor,action,detail FROM audit ORDER BY id DESC LIMIT 50').toArray(); }
  alerts() { return this.ctx.storage.sql.exec('SELECT id,at,subject,recipient,attempts,state,message_id FROM alerts ORDER BY at DESC LIMIT 50').toArray(); }
  async enqueue(alert: Alert): Promise<void> {
    const s=this.state().settings;
    this.ctx.storage.sql.exec('INSERT OR IGNORE INTO alerts (id,at,subject,body,recipient,next_at) VALUES (?,?,?,?,?,?)',alert.id,new Date().toISOString(),alert.subject,alert.text,s.alertEmail,Date.now());
    this.ctx.storage.sql.exec('DELETE FROM alerts WHERE at < ? AND state != \'pending\'',new Date(Date.now()-90*86400000).toISOString());
    const alarm=await this.ctx.storage.getAlarm();
    if(alarm===null || alarm>Date.now()+1000) await this.ctx.storage.setAlarm(Date.now()+1000);
  }
  async testEmail(actor: string): Promise<{queued:boolean;error?:string}> {
    const recent=this.ctx.storage.sql.exec<{at:string}>('SELECT at FROM audit WHERE action=\'test_email\' ORDER BY id DESC LIMIT 1').toArray()[0];
    if (recent && Date.now()-Date.parse(recent.at) < 60_000) return {queued:false,error:'test_email_limit'};
    this.ctx.storage.sql.exec('INSERT INTO audit (at,actor,action,detail) VALUES (?,?,?,?)',new Date().toISOString(),actor,'test_email','{}');
    this.ctx.storage.sql.exec('DELETE FROM audit WHERE id NOT IN (SELECT id FROM audit ORDER BY id DESC LIMIT 200)');
    await this.enqueue({id:'test-'+crypto.randomUUID(),subject:'小酒单 · 告警邮件测试',text:'这是一封管理后台发出的测试邮件。收到它说明告警发送链路已连通。\n管理后台：https://admin.menulet.app'});
    return {queued:true};
  }
  async alarm(): Promise<void> {
    // Persist attempts before I/O. At most six deliveries per alert, bounded batch, no retry storm.
    const due=this.ctx.storage.sql.exec<{id:string;subject:string;body:string;recipient:string;attempts:number}>('SELECT * FROM alerts WHERE state=\'pending\' AND next_at<=? ORDER BY next_at LIMIT 5',Date.now()).toArray();
    for (const row of due) {
      const attempt=row.attempts+1;
      this.ctx.storage.sql.exec('UPDATE alerts SET attempts=?,next_at=? WHERE id=?',attempt,Date.now()+Math.min(3600000,60_000*2**attempt),row.id);
      try {
        const result=await this.env.EMAIL.send({from:{email:this.env.ALERT_SENDER,name:'小酒单运维'},to:row.recipient,subject:row.subject,text:row.body});
        this.ctx.storage.sql.exec('UPDATE alerts SET state=\'sent\',message_id=? WHERE id=?',result.messageId,row.id);
      } catch {
        this.ctx.storage.sql.exec('UPDATE alerts SET state=? WHERE id=?',attempt>=6?'failed':'pending',row.id);
      }
    }
    // Interrupted final attempts are also terminal; a crash cannot turn into unbounded retries.
    this.ctx.storage.sql.exec('UPDATE alerts SET state=\'failed\' WHERE state=\'pending\' AND attempts>=6');
    const next=this.ctx.storage.sql.exec<{due:number|null}>('SELECT MIN(next_at) AS due FROM alerts WHERE state=\'pending\'').one().due;
    if (next !== null) await this.ctx.storage.setAlarm(Math.max(Date.now()+1000,next));
  }
  async checkProvider(): Promise<void> {
    const p=this.state().provider;
    if (!p) return;
    if (p.creditUsd < 20) await this.enqueue({id:'credit-low-'+p.verifiedAt,subject:'小酒单 · 供应商额度偏低',text:`最近核验的组织共享赠额为 $${p.creditUsd}（${p.verifiedAt}）。这不是实时余额，请到 OpenAI 控制台 核验并处理。`});
    if (Date.parse(p.expiresAt)-Date.now() < 7*86400000) await this.enqueue({id:'credit-expiry-'+p.expiresAt,subject:'小酒单 · API 赠额即将到期',text:`组织共享赠额有效期：${p.expiresAt}。请核验续赠或充值，避免识酒中断。后台：https://admin.menulet.app`});
    if (Date.now()-Date.parse(p.verifiedAt) > 7*86400000) await this.enqueue({id:'credit-stale-'+new Date().toISOString().slice(0,10),subject:'小酒单 · 请更新供应商余额记录',text:'供应商余额记录已超过 7 天。后台展示的是人工核验快照，不是实时余额；请在 OpenAI 控制台 核验后更新。'});
  }
}
