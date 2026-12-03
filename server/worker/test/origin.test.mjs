import {test} from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import {once} from 'node:events';
import {createOrigin} from '../src/origin-server.mjs';

test('private origin makes a new TLS request with only server credentials and bounded output', async t => {
  let options;
  const upstream=http.createServer((req,res)=> {
    let data=''; req.on('data',c=>data+=c); req.on('end',()=>{
      assert.equal(req.headers.authorization,'Bearer server-key');
      assert.equal(req.headers['cf-connecting-ip'],undefined);
      assert.equal(req.headers['cf-ipcountry'],undefined);
      assert.equal(JSON.parse(data).model,'test-model');
      res.writeHead(200,{'x-request-id':'req_test','cf-ray':'aabbccddeeff0011-LAX','x-private':'hidden'}).end(JSON.stringify({status:'completed'}));
    });
  }).listen(0,'127.0.0.1');
  await once(upstream,'listening'); t.after(()=>upstream.close());
  const origin=createOrigin('server-key',(opts,callback)=>{
    options=opts;
    return http.request({...opts,hostname:'127.0.0.1',port:upstream.address().port},callback);
  }).listen(0,'127.0.0.1');
  await once(origin,'listening'); t.after(()=>origin.close());
  const base='http://127.0.0.1:'+origin.address().port;
  assert.equal((await fetch(base+'/health')).status,200);
  assert.equal((await fetch(base+'/v1/models',{method:'POST'})).status,404);
  const response=await fetch(base+'/v1/responses',{method:'POST',headers:{'CF-IPCountry':'CN','CF-Connecting-IP':'127.0.0.2','Authorization':'Bearer client-key'},body:JSON.stringify({model:'test-model'})});
  assert.equal(options.hostname,'api.openai.com');
  assert.equal(options.port,443);
  assert.deepEqual(await response.json(),{status:'completed'});
  assert.equal(response.headers.get('x-request-id'),'req_test');
  assert.equal(response.headers.get('x-private'),null);
});

test('origin bounds image bodies and upstream responses',async t=>{
  const upstream=http.createServer((_req,res)=>res.end('x'.repeat(200_001))).listen(0,'127.0.0.1');
  await once(upstream,'listening');t.after(()=>upstream.close());
  const origin=createOrigin('server-key',(opts,callback)=>http.request({...opts,hostname:'127.0.0.1',port:upstream.address().port},callback)).listen(0,'127.0.0.1');
  await once(origin,'listening');t.after(()=>origin.close());
  const url='http://127.0.0.1:'+origin.address().port+'/v1/responses';
  assert.equal((await fetch(url,{method:'POST',body:'x'.repeat(4_500_001)})).status,413);
  assert.equal((await fetch(url,{method:'POST',body:'{}'})).status,502);
});
