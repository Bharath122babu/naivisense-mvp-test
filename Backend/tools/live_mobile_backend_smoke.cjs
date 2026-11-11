'use strict';
/** True HTTP checks against the shipped FastAPI and the shipped TypeScript API client.
 * This tool never prints passwords or bearer tokens, and does not create patients.
 */
const assert = require('node:assert/strict');
const {ApiClient, ApiError} = require('../expo/dist-contracts/api/client.js');
const base = (process.env.SMOKE_API_BASE_URL || 'http://127.0.0.1:8000/api/v1').replace(/\/+$/, '');
const origin = new URL(base).origin;
const status = async (path, options) => {
  const response = await fetch(origin + path, {...options, signal:AbortSignal.timeout(8000)});
  const raw = await response.text();
  let data = null;
  try { data = raw ? JSON.parse(raw) : null; } catch { throw Error(`${path}: response is not JSON`); }
  return {response, data};
};
(async () => {
  assert.equal(new URL(base).pathname,'/api/v1','API base must end in /api/v1');
  const health = await status('/health');
  assert.equal(health.response.status,200,'health endpoint unavailable');
  assert.equal(health.data?.status,'ok');
  console.log('PASS /health');
  const ready = await status('/ready');
  assert.equal(ready.response.status,200,`backend not ready: HTTP ${ready.response.status}`);
  assert.equal(ready.data?.status,'ready');
  console.log('PASS /ready (DB and runtime service checks)');
  const protectedGet = await status('/api/v1/auth/me');
  assert.equal(protectedGet.response.status,401,'auth/me must require authentication');
  console.log('PASS /auth/me denies anonymous');
  const records = await status('/api/v1/children');
  assert.equal(records.response.status,401,'children endpoint must require authentication');
  console.log('PASS /children denies anonymous');
  const bad = await status('/api/v1/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({phone:'+919999999999',password:'invalid-smoke-password'})});
  assert.equal(bad.response.status,401,'invalid login must reject');
  console.log('PASS invalid login denied');
  if (process.env.SMOKE_PHONE && process.env.SMOKE_PASSWORD) {
    // Never allow deliberately insecure test transport to run against a remote host.
    const u = new URL(base);
    if (u.protocol!=='https:' && !['127.0.0.1','localhost','::1'].includes(u.hostname))
      throw Error('HTTP credential smoke requires loopback; use HTTPS for remote endpoints');
    let record=null;
    const storage={
      read:async()=>record,write:async value=>{record=value;},clear:async()=>{record=null;},
      isLogoutPending:async()=>false,setLogoutPending:async()=>{}
    };
    const client = new ApiClient({baseUrl:base,requireHttps:u.protocol==='https:',storage});
    const auth=await client.post('/auth/login',{phone:process.env.SMOKE_PHONE,password:process.env.SMOKE_PASSWORD},{auth:false});
    assert.ok(auth?.user?.id || auth?.user?._id,'authentication returned no user identity');
    assert.ok(auth?.accessToken && auth?.refreshToken,'mobile bearer credentials missing');
    const uid=auth.user._id || auth.user.id;
    await client.saveSession({accessToken:auth.accessToken,refreshToken:auth.refreshToken,userId:uid});
    const me=await client.get('/auth/me');
    assert.equal(me._id || me.id,uid,'mobile API identity mismatch');
    console.log('PASS native API client login -> bearer /auth/me');
    await client.post('/auth/logout',undefined,{idempotent:false});
    await client.clearSession();
    console.log('PASS authenticated logout through native API client');
  } else {
    console.log('SKIP credential login: configure SMOKE_PHONE and SMOKE_PASSWORD for a dedicated test account');
  }
  console.log('SMOKE PASS: this is not a production/mobile-device certification.');
})().catch(e=>{console.error('SMOKE FAIL:',e instanceof ApiError ? `${e.code} HTTP ${e.status}: ${e.message}` : e.message);process.exitCode=1;});
