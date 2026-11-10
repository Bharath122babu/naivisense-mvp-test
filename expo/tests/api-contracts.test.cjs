const test = require('node:test');
const assert = require('node:assert/strict');
const { ApiClient, ApiError, makeUrl, needsIdempotency } = require('../dist-contracts/api/client.js');
const { PersistentOperations, canonical } = require('../dist-contracts/api/operations.js');
const { isScheduled, loggedFor, centreDate, sameOccurrence, planCurrent } = require('../dist-contracts/lib/schedule.js');

const BASE = 'https://local.test/api/v1';
const makeStorage = (start = null) => {
  let current = start;
  let pending = false;
  return {
    read: async () => current,
    write: async value => { current = value; },
    clear: async () => { current = null; },
    isLogoutPending: async () => pending,
    setLogoutPending: async value => { pending = value; },
    inspect: () => ({ current, pending }),
  };
};
const json = (body, status=200, headers={}) => new Response(JSON.stringify(body), {
  status, headers: { 'Content-Type':'application/json', ...headers }
});
const session = (userId='u-1', accessToken='a1', refreshToken='r1') => ({ userId, accessToken, refreshToken });
const httpError = (status, code='UNAUTHORIZED') => json({error:{code,message:code}},status);

test('URL builder rejects traversal, external paths and incorrect backend root', () => {
  assert.equal(makeUrl(BASE, '/children', { childId:'a b' }), `${BASE}/children?childId=a+b`);
  assert.throws(()=>makeUrl(BASE,'https://evil.test'), ApiError);
  assert.throws(()=>makeUrl(BASE,'/children/../admin'), ApiError);
  assert.throws(()=>new ApiClient({baseUrl:'https://host.invalid/', storage:makeStorage()}), ApiError);
});

test('session persisted before exposure and bearer authorization is attached', async () => {
  const storage=makeStorage(); const headers=[];
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:async (_, req)=>{
    headers.push(req.headers);return json({_id:'u-1',name:'Test'});
  }});
  await client.saveSession(session());
  assert.deepEqual(storage.inspect().current, session());
  assert.equal((await client.get('/auth/me'))._id, 'u-1');
  assert.equal(headers[0].Authorization,'Bearer a1');
});

test('single-flight token refresh across simultaneous expired requests', async () => {
  let refreshes=0, resource=0;
  const storage=makeStorage(session());
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:async (url,req)=>{
    if (url.endsWith('/auth/refresh')) {
      refreshes++;
      assert.equal(JSON.parse(req.body).refreshToken,'r1');
      await new Promise(resolve=>setTimeout(resolve,12));
      return json({accessToken:'a2',refreshToken:'r2'});
    }
    if (req.headers.Authorization==='Bearer a1') return httpError(401);
    resource++;
    return json({ok:true});
  }});
  await client.loadSession();
  const result=await Promise.all(Array.from({length:5}, (_,i)=>client.get(`/children/${i}`)));
  assert.equal(result.length,5);
  assert.equal(refreshes,1);
  assert.equal(resource,5);
  assert.equal(storage.inspect().current.refreshToken,'r2');
});

test('a transient refresh network failure does not erase offline credentials', async () => {
  const storage=makeStorage(session());
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:async (url)=>{
    if (url.endsWith('/auth/refresh')) throw new Error('Disconnected');
    return httpError(401);
  }});
  await client.loadSession();
  await assert.rejects(()=>client.get('/children'), e=>e instanceof ApiError && e.code==='NETWORK_UNAVAILABLE');
  assert.equal(storage.inspect().current.userId,'u-1');
});

test('revoked refresh token clears session and triggers signed-out callback', async () => {
  const storage=makeStorage(session()); const revoked=[];
  const client=new ApiClient({baseUrl:BASE,storage,onRevoked:user=>revoked.push(user),fetchFn:async()=>httpError(401)});
  await client.loadSession();
  await assert.rejects(()=>client.get('/children'),e=>e instanceof ApiError && e.status===401);
  assert.equal(storage.inspect().current,null);
  assert.deepEqual(revoked,['u-1']);
});

test('pending sign-out stops all reads and reauthentication', async () => {
  const storage=makeStorage(session());await storage.setLogoutPending(true);
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:async()=>{ throw Error('must not call'); }});
  await assert.rejects(()=>client.loadSession(),e=>e.code==='SIGN_OUT_PENDING');
  await client.loadSession(true);
  await assert.rejects(()=>client.get('/children'),e=>e.code==='SIGN_OUT_PENDING');
});

test('changing account invalidates any in-flight results', async()=>{
  let respond;
  const storage=makeStorage(session());
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:()=>new Promise(resolve=>{respond=resolve;})});
  await client.loadSession();
  const pending=client.get('/children');
  await new Promise(resolve=>setImmediate(resolve));
  await client.saveSession(session('u-2','a2','r2'));
  respond(json([{_id:'private-u1'}]));
  await assert.rejects(pending,e=>e.code==='ACCOUNT_CHANGED');
});

test('pagination follows X-Next-Offset without dropping records', async()=>{
  const seen=[];const storage=makeStorage(session());
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:async(url)=>{
    seen.push(url);
    const offset=new URL(url).searchParams.get('offset');
    if (!offset) return json([{_id:'1'}],200,{'x-next-offset':'1'});
    if (offset==='1') return json([{_id:'2'}],200,{'x-next-offset':'2'});
    return json([{_id:'3'}]);
  }});
  await client.loadSession();
  assert.deepEqual((await client.get('/children')).map(v=>v._id),['1','2','3']);
  assert.equal(seen.length,3);
});

test('persisted operation token survives ambiguous network error then clears on success', async()=>{
  const map=new Map();let seq=0;
  const store=new PersistentOperations({
    read:async k=>map.get(k)??null,write:async(k,v)=>{map.set(k,v);},remove:async k=>{map.delete(k);}
  },{hash: async s=>require('node:crypto').createHash('sha256').update(s).digest('hex'),nonce:()=>`op-${++seq}`});
  const seen=[]; let fail=true;
  const storage=makeStorage(session());
  const client=new ApiClient({baseUrl:BASE,storage,operations:store,fetchFn:async(url,req)=>{
    seen.push(req.headers['Idempotency-Key']);
    if (fail) {fail=false;throw new Error('Network uncertain');}
    return json({_id:'child'});
  }});
  await client.loadSession();
  await assert.rejects(()=>client.post('/children',{name:'X'}));
  const received=await client.post('/children',{name:'X'});
  assert.equal(received._id,'child');
  assert.deepEqual(seen,['op-1','op-1']);
  assert.equal(map.size,0);
});

test('canonical payload hashing is insensitive to object key order',()=>{
  assert.deepEqual(canonical({z:1,a:{b:3,a:4}}),canonical({a:{a:4,b:3},z:1}));
  assert.equal(needsIdempotency('/children'),true);
  assert.equal(needsIdempotency('/sessions'),true);
  assert.equal(needsIdempotency('/auth/logout'),false);
});

test('weekly schedule uses centre calendar and consistent completion occurrence',()=>{
  const mon=centreDate(new Date('2026-11-09T09:00:00Z'),0);
  const tue=centreDate(new Date('2026-11-10T09:00:00Z'),0);
  const item={task_id:'task-1',frequency:'weekly',days_of_week:['monday','wednesday']};
  assert.equal(isScheduled(item,mon),true);
  assert.equal(isScheduled(item,tue),false);
  assert.equal(loggedFor(item,[{task_id:'task-1',log_date:'2026-11-09',status:'completed'}],mon,0),true);
  assert.equal(loggedFor(item,[{task_id:'task-1',log_date:'2026-11-09'}],tue,0),false);
  assert.equal(planCurrent({is_current:true,is_active:true}),true);
  assert.equal(planCurrent({is_current:false,is_active:true}),false);
});

const { sessionCentreDate } = require('../dist-contracts/data/domain.js');
test('pre-aborted request cannot dispatch a network request', async () => {
  let calls = 0;
  const client = new ApiClient({ baseUrl: BASE, storage: makeStorage(session()), fetchFn: async () => { calls++; return json({ok:true}); } });
  await client.loadSession();
  const controller = new AbortController(); controller.abort();
  await assert.rejects(client.request('GET','/children', {signal:controller.signal}),e=>e.code==='CANCELLED');
  assert.equal(calls,0);
});
test('already-aborted signal cannot dispatch after request asynchronously checks logout state', async () => {
  let calls=0; let resolveStorage;
  const storage=makeStorage(session());
  storage.isLogoutPending=()=>new Promise(resolve=>{resolveStorage=resolve;});
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:async()=>{calls++;return json({ok:true});}});
  const pending=client.request('GET','/children',{signal:new AbortController().signal,auth:false});
  // A separate pre-aborted request must always short-circuit even with storage delays.
  const aborter=new AbortController(); aborter.abort();
  await assert.rejects(client.request('GET','/children',{signal:aborter.signal,auth:false}),e=>e.code==='CANCELLED');
  resolveStorage(false); await pending; assert.equal(calls,1);
});
test('abort during request produces CANCELLED, not a timeout',async()=>{
  const storage=makeStorage(session()); const aborter=new AbortController();
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:async(_url,request)=>new Promise((_resolve,reject)=>{
    request.signal.addEventListener('abort',()=>reject(new Error('aborted')),{once:true});
  })});
  await client.loadSession();
  const pending=client.request('GET','/children',{signal:aborter.signal});
  await new Promise(resolve=>setImmediate(resolve));aborter.abort();
  await assert.rejects(pending,e=>e.code==='CANCELLED');
});
test('HTTP is denied by default, allowed only by an explicit developer option',()=>{
  assert.throws(()=>new ApiClient({baseUrl:'http://localhost:8000/api/v1',storage:makeStorage()}),e=>e.code==='TLS_REQUIRED');
  assert.doesNotThrow(()=>new ApiClient({baseUrl:'http://localhost:8000/api/v1',storage:makeStorage(),requireHttps:false}));
  assert.throws(()=>new ApiClient({baseUrl:'https://user:secret@test.local/api/v1',storage:makeStorage()}),e=>e.code==='CONFIG_ERROR');
});
test('API GET deduplication does not combine requests with independent cancellation signals',async()=>{
  let calls=0;
  const storage=makeStorage(session());
  const client=new ApiClient({baseUrl:BASE,storage,fetchFn:async()=>{calls++;return json([]);}});
  await client.loadSession();
  const a=new AbortController(),b=new AbortController();
  await Promise.all([client.request('GET','/children',{signal:a.signal}),client.request('GET','/children',{signal:b.signal})]);
  assert.equal(calls,2);
});
test('centre scheduled date remains centre-local irrespective of the device timezone',()=>{
  assert.equal(sessionCentreDate({center_scheduled_at:'2026-11-10T14:30:00',center_timezone:'Asia/Kolkata'}),
    '2026-11-10 14:30 (Asia/Kolkata)');
  assert.equal(sessionCentreDate({scheduled_at_utc:'2026-11-10T09:00:00Z'}), '2026-11-10 09:00 UTC');
});

test('account identity response is validated at the network boundary',()=>{
  const {assertValidUser}=require('../dist-contracts/data/domain.js');
  const example={_id:'a'.repeat(24),role:'parent',name:'Synthetic Tester',phone:'+910000000000'};
  assert.deepEqual(assertValidUser(example),example);
  assert.throws(()=>assertValidUser({...example,role:'platform_superuser'}),/Invalid account/);
  assert.throws(()=>assertValidUser({...example,_id:'unknown'}),/Invalid account/);
  assert.throws(()=>assertValidUser(null),/Invalid account/);
});
test('clinical signed media cannot redirect outside the configured API origin',()=>{
  const {backendMediaUri}=require('../dist-contracts/lib/media.js');
  const base='https://api.example.test/api/v1',path=`/api/v1/media/photos/${'f'.repeat(24)}.png?expires=9999999999&signature=test`;
  assert.equal(backendMediaUri(base,path),`https://api.example.test${path}`);
  assert.equal(backendMediaUri(base,'https://evil.example.test'+path),null);
  assert.equal(backendMediaUri(base,'/api/v1/media/videos/'+('f'.repeat(24))+'.mp4?expires=1&signature=test'),null);
  assert.equal(backendMediaUri(base,'/api/v1/media/photos/../secrets?expires=1&signature=abc'),null);
  assert.equal(backendMediaUri(base,'javascript:alert(1)'),null);
});
