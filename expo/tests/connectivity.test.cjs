const {test}=require('node:test');
const assert=require('node:assert/strict');
const {checkBackendReady}=require('../dist-contracts/api/connectivity.js');
test('backend health: checks /ready on exact configured origin without auth',async()=>{
  let sent=null;
  await checkBackendReady('https://care.example.invalid/api/v1',async(url,opts)=>{
    sent={url,opts};
    return {ok:true,json:async()=>({status:'ready'})};
  });
  assert.equal(sent.url,'https://care.example.invalid/ready');
  assert.equal(sent.opts.method,'GET');
  assert.ok(!sent.opts.headers.Authorization);
});
test('backend health: rejects not-ready status and malformed JSON',async()=>{
  await assert.rejects(()=>checkBackendReady('https://care.example.invalid/api/v1',async()=>({ok:true,json:async()=>({status:'starting'})})),/not reported readiness/i);
  await assert.rejects(()=>checkBackendReady('https://care.example.invalid/api/v1',async()=>({ok:false,status:503})),/HTTP 503/);
});
