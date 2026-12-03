import { DurableObject } from 'cloudflare:workers';
import source from './origin-server.mjs';
import { sha256 } from './protocol';

// A deployment gets its own code version. Replaced containers sleep after two idle minutes.
export const ORIGIN_NAME = 'recognition-' + sha256(source).slice(0, 12);
const bootstrap = '\nconst server=createOrigin(process.env.OPENAI_API_KEY);server.headersTimeout=10000;server.requestTimeout=35000;server.listen(8080,"0.0.0.0");';

export class VisionOrigin extends DurableObject<Env> {
  private starting?: Promise<void>;

  private async ready() {
    const container = this.ctx.container!;
    if (!container.running) container.start({image: 'cloudflare/debian-trixie', instance: 'lite', enableInternet: true,
      entrypoint: ['node', '--input-type=module', '-e', source + bootstrap], env: {OPENAI_API_KEY: this.env.OPENAI_API_KEY}});
    await container.setInactivityTimeout(120_000);
    for (let attempt = 0; attempt < 20; attempt++) {
      try {
        const response = await container.getTcpPort(8080).fetch('http://container/health', {signal: AbortSignal.timeout(500)});
        await response.body?.cancel();
        if (response.ok) return;
      } catch { /* Wait only while the container is starting. */ }
      await scheduler.wait(250);
    }
    throw new Error('origin_not_ready');
  }

  async fetch(request: Request): Promise<Response> {
    this.starting ??= this.ready().finally(() => { this.starting = undefined; });
    await this.starting;
    const path = new URL(request.url).pathname;
    return this.ctx.container!.getTcpPort(8080).fetch(new Request('http://container' + path, request));
  }
}
