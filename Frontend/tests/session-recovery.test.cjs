const test=require('node:test');const assert=require('node:assert/strict');
const {recoveryView}=require('../dist-contracts/auth/recoveryPolicy.js');
test('unverified account remains masked and allows retry or secure logout',()=>{
 const view=recoveryView('unavailable');
 assert.equal(view.primary,'retry'); assert.equal(view.allowSignout,true);
 assert.match(view.description,/No account data is shown/);
});
test('pending sign-out never allows re-entry or duplicate sign-out initiation',()=>{
 const view=recoveryView('signOutPending');assert.equal(view.primary,'signout');
 assert.equal(view.allowSignout,false);
 assert.match(view.description,/server/);
});
test('during boot or authenticated state recovery displays no account details',()=>{
 for(const state of ['boot','authenticated','unauthenticated']){
  const view=recoveryView(state);assert.equal(view.primary,null);
  assert.ok(!/child|phone|name|centre/i.test(view.title));
 }
});
