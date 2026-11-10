const test=require('node:test'),assert=require('node:assert/strict');
const {createDietRequestPayload,transitionDietRequest}=require('../dist-contracts/api/dietRequests.js');
const id='c'.repeat(24);
test('diet request emits FastAPI child_id and non-empty clinical reason',()=>{
 assert.deepEqual(createDietRequestPayload({childId:id,reason:'  Feeding concern  ',notes:'See prior record'}),{child_id:id,reason:'Feeding concern',notes:'See prior record'});
 assert.throws(()=>createDietRequestPayload({childId:id,reason:' '}),/reason/);
 assert.throws(()=>createDietRequestPayload({childId:'not-an-id',reason:'Concern'}),/child/);
});
test('dietician request transitions reject invalid sequence',()=>{
 assert.deepEqual(transitionDietRequest(id,'requested','accepted'),{path:`/diet-requests/${id}`,body:{status:'accepted'}});
 assert.deepEqual(transitionDietRequest(id,'accepted','in_progress'),{path:`/diet-requests/${id}`,body:{status:'in_progress'}});
 assert.throws(()=>transitionDietRequest(id,'completed','accepted'),/status changed/);
 assert.throws(()=>transitionDietRequest(id,'requested','in_progress'),/status changed/);
});
