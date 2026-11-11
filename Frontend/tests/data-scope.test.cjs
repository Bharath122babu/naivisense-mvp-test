const test=require('node:test'),assert=require('node:assert/strict');
const {remoteIdentityScope}=require('../dist-contracts/lib/dataScope.js');
test('server-bound view data is scoped to account, centre, role, and signed-in status',()=>{
 const a=remoteIdentityScope('authenticated','a'.repeat(24),'c'.repeat(24),'therapist');
 assert.notEqual(a,remoteIdentityScope('authenticated','b'.repeat(24),'c'.repeat(24),'therapist'));
 assert.notEqual(a,remoteIdentityScope('authenticated','a'.repeat(24),'d'.repeat(24),'therapist'));
 assert.notEqual(a,remoteIdentityScope('authenticated','a'.repeat(24),'c'.repeat(24),'parent'));
 assert.notEqual(a,remoteIdentityScope('signOutPending',null));
 assert.equal(remoteIdentityScope('unauthenticated',null),'closed:unauthenticated');
});
