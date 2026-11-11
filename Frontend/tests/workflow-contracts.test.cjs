const test = require('node:test');
const assert = require('node:assert/strict');
const {createWorkflows,requireRevision,checkedNotes} = require('../dist-contracts/api/workflows.js');
const SID='a'.repeat(24), FID='b'.repeat(24), RID='c'.repeat(24);
const calls=[];
const mock={};
for (const method of ['get','post','patch','put','delete']) mock[method] = async (...args)=>{
  calls.push({method,args}); return method==='get'? {data:null,draft_version:'none'}:{ok:true};
};
const w=createWorkflows(mock);
const take=()=>{const result=calls.splice(0); assert.equal(result.length,1);return result[0];};

test('session note draft edit uses exact server revision, not guessed optimistic update',async()=>{
  await w.saveDraft(SID,{notes:'Child observations',publish_to_parent:false},'rev-1');
  const c=take(); assert.equal(c.method,'put');assert.equal(c.args[0],`/sessions/${SID}/note-draft`);
  assert.deepEqual(c.args[1],{notes:'Child observations',publish_to_parent:false,expected_draft_version:'rev-1'});
});
test('read and delete drafts preserve server If-Match',async()=>{
  await w.getDraft(SID);assert.equal(take().args[0],`/sessions/${SID}/note-draft`);
  await w.deleteDraft(SID,'draft-v3');const c=take();assert.equal(c.method,'delete');
  assert.deepEqual(c.args[1],{ifMatch:'draft-v3'});
});
test('note submit and edit both use draft and session revisions',async()=>{
  const body={publish_to_parent:true,what_worked:'Great'};
  await w.submitNotes(SID,body,'session-v1','none');let c=take();
  assert.equal(c.method,'post');assert.equal(c.args[0],`/sessions/${SID}/notes`);
  assert.equal(c.args[1].expected_edit_version,'session-v1');assert.equal(c.args[1].expected_draft_version,'none');
  assert.deepEqual(c.args[2],{idempotent:false});
  await w.editNotes(SID,body,'session-v2','draft-v1');c=take();
  assert.equal(c.method,'patch');assert.equal(c.args[0],`/session-notes/${SID}/notes`);
  assert.equal(c.args[1].expected_edit_version,'session-v2');
});
test('clinical notes reject invalid values before request',async()=>{
  assert.throws(()=>checkedNotes({notes:'x'.repeat(10001),publish_to_parent:true}),/exceeds/);
  assert.throws(()=>checkedNotes({behavior_score:10.5,publish_to_parent:true}),/integer/);
  assert.throws(()=>checkedNotes({behavior_score:11,publish_to_parent:true}),/integer/);
  assert.throws(()=>requireRevision(undefined),/revision missing/);
  assert.equal(calls.length,0);
});
test('outcome requires reason and a server revision',async()=>{
  assert.throws(()=>w.outcome(SID,'no_show',' ','v1'),/Enter/);
  assert.throws(()=>w.outcome(SID,'completed','Attended',''),/revision missing/);
  await w.outcome(SID,'completed','Attended','s-r1');const c=take();
  assert.equal(c.args[0],`/sessions/${SID}/outcome`);
  assert.deepEqual(c.args[1],{status:'completed',reason:'Attended',expected_edit_version:'s-r1'});
});
test('parent change request preserves centre-local time and reason',async()=>{
  assert.throws(()=>w.requestChange(SID,'reschedule','Move to later'),/centre-local/);
  await w.requestChange(SID,'reschedule',' School hours ','2026-11-12T14:30');const c=take();
  assert.deepEqual(c.args[1],{kind:'reschedule',reason:'School hours',requested_local:'2026-11-12T14:30'});
  await w.requestChange(SID,'cancel','Unwell');const cancelled=take();
  assert.equal('requested_local' in cancelled.args[1],false);
});
test('staff change decisions are validated and use exact paths',async()=>{
  await w.decideChange(RID,'declined','Existing appointment required');const c=take();
  assert.equal(c.method,'patch');assert.equal(c.args[0],`/session-change-requests/${RID}`);
  assert.deepEqual(c.args[1],{status:'declined',resolution:'Existing appointment required'});
});
test('staff reply contract uses reply, not therapist_reply',async()=>{
  await w.replyFeedback(FID,'We will follow up.');const c=take();
  assert.equal(c.method,'patch');assert.equal(c.args[0],`/session-feedback/${FID}/reply`);
  assert.deepEqual(c.args[1],{reply:'We will follow up.'});
});
test('membership requires identity confirmation and role before approving',async()=>{
  assert.throws(()=>w.decideMembership(RID,'approve',false,'therapist'),/Verify/);
  assert.throws(()=>w.decideMembership(RID,'approve',true),/Verify/);
  await w.decideMembership(RID,'approve',true,'therapist');const c=take();
  assert.equal(c.args[0],`/centre/join-requests/${RID}/decision`);
  assert.deepEqual(c.args[1],{decision:'approve',identity_confirmed:true,role:'therapist'});
  await w.decideMembership(RID,'reject',false);const rejected=take();
  assert.deepEqual(rejected.args[1],{decision:'reject',identity_confirmed:false});
});
test('centre transitions enforce reason on rejection/suspension',async()=>{
  assert.throws(()=>w.transitionCentre(RID,'reject'),/Enter/);
  await w.transitionCentre(RID,'suspend','Confirmed policy violation');const c=take();
  assert.equal(c.args[0],`/admin/centres/${RID}/suspend`);
  assert.deepEqual(c.args[1],{reason:'Confirmed policy violation'});
  await w.transitionCentre(RID,'approve');const approved=take();
  assert.equal(approved.args[1],undefined);
});
test('client rejects malformed external or path-injection identifiers',async()=>{
  assert.throws(()=>w.getDraft('../admin'),/identifier/);
  assert.throws(()=>w.replyFeedback('not an id','Hello'),/identifier/);
  assert.equal(calls.length,0);
});

test('diet meal logging sends server-approved completion payload and avoids local state guessing',async()=>{
  await w.logMeal(SID,'meal-1','Ate normally');const c=take();
  assert.equal(c.args[0],`/diet-plans/${SID}/meals/meal-1/log`);
  assert.deepEqual(c.args[1],{status:'completed',notes:'Ate normally'});
  assert.deepEqual(c.args[2],{idempotent:false});
  assert.throws(()=>w.logMeal(SID,'../admin',''),/Invalid meal/);
});

test('clinician appointment edits and cancellation require current server revision',async()=>{
  assert.throws(()=>w.updateSession(SID,'rev','2026-11-13',45),/centre-local/);
  assert.throws(()=>w.updateSession(SID,'rev','2026-11-13T12:00',12),/Duration/);
  await w.updateSession(SID,'session-v1','2026-11-13T12:00',45);
  const updated=take();assert.equal(updated.method,'patch');assert.equal(updated.args[0],`/sessions/${SID}`);
  assert.deepEqual(updated.args[1],{scheduled_local:'2026-11-13T12:00',duration_min:45,expected_edit_version:'session-v1',override_availability:false});
  await w.cancelSession(SID,'session-v2');const cancelled=take();
  assert.equal(cancelled.method,'delete');assert.deepEqual(cancelled.args[1],{ifMatch:'session-v2'});
});

test('payment creation preserves amount precision and starts pending',async()=>{
  const calls=[];const client={post:async(...args)=>{calls.push(args);return {status:'pending'};},get:async()=>{},patch:async()=>{},put:async()=>{},delete:async()=>{}};
  const {createWorkflows,parseINRPaise}=require('../dist-contracts/api/workflows.js');
  assert.equal(parseINRPaise('123.45'),12345);
  assert.equal(parseINRPaise('0.01'),1);
  for(const value of ['0','-1','1.001','1e3','1000001','2.999','100,000']){
    assert.throws(()=>parseINRPaise(value),Error);
  }
  const id='1'.repeat(24),child='2'.repeat(24);
  await createWorkflows(client).createPendingPayment({parentId:id,childId:child,amountRupees:'123.45',kind:'session_fee',notes:'manual invoice'});
  assert.equal(calls[0][0],'/payments');
  assert.deepEqual(calls[0][1],{parent_id:id,child_id:child,amount_paise:12345,type:'session_fee',currency:'INR',status:'pending',notes:'manual invoice'});
});
test('manual payment status limits match FastAPI transitions',async()=>{
  const calls=[];const client={post:async()=>{},get:async()=>{},patch:async(...args)=>{calls.push(args);return {status:args[1].status};},put:async()=>{},delete:async()=>{}};
  const {createWorkflows}=require('../dist-contracts/api/workflows.js');
  const wf=createWorkflows(client),id='a'.repeat(24);
  await wf.reconcilePayment(id,'pending','paid');
  assert.deepEqual(calls[0],[`/payments/${id}/status`,{status:'paid'}]);
  assert.throws(()=>wf.reconcilePayment(id,'refunded','paid'),/transition/);
});
test('verification writes use originating log ID, not verification row ID',async()=>{
  const calls=[];const client={post:async(...args)=>{calls.push(args);return {status:'approved'};},get:async()=>{},patch:async()=>{},put:async()=>{},delete:async()=>{}};
  const {createWorkflows}=require('../dist-contracts/api/workflows.js');
  const id='b'.repeat(24);await createWorkflows(client).reviewVerification(id,'approved','Reviewed original evidence');
  assert.deepEqual(calls[0],[`/verification/${id}`,{status:'approved',remarks:'Reviewed original evidence'},{idempotent:false}]);
  assert.throws(()=>createWorkflows(client).reviewVerification('not-id','approved',''),/record identifier/);
});
