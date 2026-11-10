const test=require('node:test');const assert=require('node:assert/strict');
const {summarizeChildRecords}=require('../dist-contracts/api/childReport.js');
test('child report counts server-authoritative records without guessing clinical outcome',()=>{
 const report=summarizeChildRecords([{status:'completed'},{status:'scheduled'},{status:'cancelled'}],[{_id:'a'}],[{_id:'b'},{_id:'c'}]);
 assert.deepEqual(report,{totalSessions:3,completedSessions:1,upcomingSessions:1,alertCount:1,assessmentCount:2});
});
test('child report rejects malformed clinical API responses',()=>{
 assert.throws(()=>summarizeChildRecords({},[],[]));
 assert.throws(()=>summarizeChildRecords([null],[],[]));
 assert.throws(()=>summarizeChildRecords([],[1],[]));
});
