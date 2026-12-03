import http from 'node:http';
import https from 'node:https';

// Private container port, reachable only through the authenticated Worker binding.
// Establish a fresh server-side TLS connection, without forwarding client headers.
export function createOrigin(apiKey, requestUpstream = https.request) {
  let active = 0;
  return http.createServer(async (request, response) => {
    const send = (status, code) => {
      if (!response.destroyed && !response.writableEnded) response.writeHead(status, {'Content-Type': 'application/json'}).end(JSON.stringify({error: {code}}));
    };
    if (request.method === 'GET' && request.url === '/health') return response.writeHead(200).end('ready');
    if (request.method !== 'POST' || !['/v1/responses', '/v1/responses/input_tokens'].includes(request.url)) return send(404, 'not_found');
    if (active >= 8) return send(503, 'origin_busy');
    active++;
    let upstream;
    const timer = setTimeout(() => { upstream?.destroy(); send(504, 'origin_timeout'); request.destroy(); }, 32_000);
    try {
      const chunks = []; let bytes = 0;
      for await (const chunk of request) {
        bytes += chunk.length;
        if (bytes > 4_500_000) { send(413, 'image_too_large'); return; }
        chunks.push(chunk);
      }
      const body = Buffer.concat(chunks);
      await new Promise((resolve, reject) => {
        upstream = requestUpstream({hostname: 'api.openai.com', port: 443, path: request.url, method: 'POST',
          headers: {Authorization: 'Bearer ' + apiKey, 'Content-Type': 'application/json', 'Content-Length': body.length}}, incoming => {
          const output = []; let size = 0;
          incoming.on('data', chunk => {
            size += chunk.length;
            if (size > 200_000) { reject(new Error('response_too_large')); incoming.destroy(); upstream.destroy(); }
            else output.push(chunk);
          });
          incoming.on('error', reject);
          incoming.on('end', () => {
            if (size > 200_000) return;
            const headers = {'Content-Type': 'application/json', 'Cache-Control': 'no-store'};
            for (const name of ['x-request-id', 'cf-ray']) if (incoming.headers[name]) headers[name] = incoming.headers[name];
            if (!response.destroyed) response.writeHead(incoming.statusCode, headers).end(Buffer.concat(output));
            resolve();
          });
        });
        upstream.on('error', reject);
        response.once('close', () => { if (!response.writableEnded) upstream.destroy(); });
        upstream.end(body);
      });
    } catch { send(502, 'origin_unavailable'); }
    finally { clearTimeout(timer); active--; }
  });
}
