import { DurableObject } from 'cloudflare:workers';
import { verifyAssertion } from 'node-app-attest';

type DeviceRow = { public_key: string; counter: number; day: string; count: number };
export class DeviceAccess extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.ctx.storage.sql.exec('CREATE TABLE IF NOT EXISTS device (id INTEGER PRIMARY KEY CHECK(id=1), public_key TEXT NOT NULL, counter INTEGER NOT NULL, day TEXT NOT NULL, count INTEGER NOT NULL)');
    this.ctx.storage.sql.exec('CREATE TABLE IF NOT EXISTS scan (id INTEGER PRIMARY KEY CHECK(id=1), request_id TEXT NOT NULL, day TEXT NOT NULL, expires INTEGER NOT NULL)');
    this.ctx.storage.sql.exec('CREATE TABLE IF NOT EXISTS migrations (name TEXT PRIMARY KEY)');
    if (!this.ctx.storage.sql.exec("SELECT name FROM migrations WHERE name='successful_scans_v1'").toArray().length) {
      this.ctx.storage.transactionSync(() => {
        // Old counts included failed attempts. Reset once when changing quota semantics.
        this.ctx.storage.sql.exec('UPDATE device SET count=0 WHERE id=1');
        this.ctx.storage.sql.exec("INSERT INTO migrations VALUES ('successful_scans_v1')");
      });
    }
  }
  register(publicKey: string): boolean {
    // Attested keys cannot be re-enrolled to reset their replay counter or quota.
    const existing = this.ctx.storage.sql.exec<DeviceRow>('SELECT * FROM device WHERE id=1').toArray()[0];
    if (existing) return existing.public_key === publicKey;
    this.ctx.storage.sql.exec('INSERT INTO device VALUES (1, ?, 0, ?, 0)', publicKey, new Date().toISOString().slice(0, 10));
    return true;
  }
  authorize(assertion: string, payload: string, dailyLimit = Number(this.env.DEVICE_DAILY_LIMIT), requestID: string = crypto.randomUUID()): { status: number; code: string } {
    const row = this.ctx.storage.sql.exec<DeviceRow>('SELECT * FROM device WHERE id=1').toArray()[0];
    if (!row) return { status: 401, code: 'unknown_device' };
    let next: unknown;
    try {
      const result = verifyAssertion({ assertion: Buffer.from(assertion, 'base64'), payload, publicKey: row.public_key,
        bundleIdentifier: this.env.APPLE_BUNDLE_ID, teamIdentifier: this.env.APPLE_TEAM_ID, signCount: row.counter });
      next = result.signCount;
      if (typeof next !== 'number' || !Number.isSafeInteger(next) || next <= row.counter) throw new Error('counter');
    } catch { return { status: 401, code: 'invalid_assertion' }; }
    const today = new Date().toISOString().slice(0, 10), count = row.day === today ? row.count : 0;
    // All state changes are synchronous SQLite writes, without a network await between read and write.
    this.ctx.storage.sql.exec('UPDATE device SET counter=? WHERE id=1', next as number);
    const pending = this.ctx.storage.sql.exec<{expires:number}>('SELECT expires FROM scan WHERE id=1').toArray()[0];
    if (pending && pending.expires > Date.now()) return { status: 429, code: 'scan_in_progress' };
    if (count >= dailyLimit) return { status: 429, code: 'device_limit' };
    this.ctx.storage.sql.exec('INSERT OR REPLACE INTO scan VALUES (1,?,?,?)', requestID, today, Date.now()+90_000);
    return { status: 200, code: 'ok' };
  }

  finish(requestID: string, recognized: boolean): void {
    const scan = this.ctx.storage.sql.exec<{request_id:string;day:string}>('SELECT request_id,day FROM scan WHERE id=1').toArray()[0];
    if (!scan || scan.request_id !== requestID) return;
    this.ctx.storage.transactionSync(() => {
      if (recognized) this.ctx.storage.sql.exec('UPDATE device SET count=CASE WHEN day=? THEN count+1 ELSE 1 END, day=? WHERE id=1',scan.day,scan.day);
      this.ctx.storage.sql.exec('DELETE FROM scan WHERE id=1');
    });
  }
}
