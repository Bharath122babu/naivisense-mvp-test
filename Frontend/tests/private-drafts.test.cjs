const test=require('node:test');const assert=require('node:assert/strict');
const {childDraftKey,privateDraftPath,parseDraftEnvelope}=require('../dist-contracts/api/privateDrafts.js');
test('private child draft is scoped by new child or opaque child ID',()=>{
 assert.equal(privateDraftPath(childDraftKey()),'/form-drafts/child-enrollment:new');
 assert.equal(privateDraftPath(childDraftKey('a'.repeat(24))),`/form-drafts/child-enrollment:${'a'.repeat(24)}`);
 assert.throws(()=>childDraftKey('../api/v1'));
 assert.throws(()=>privateDraftPath('other:session'));
});
test('private draft envelope validates revision and object payload',()=>{
 assert.deepEqual(parseDraftEnvelope({content:null}),{content:null,updated_at:undefined});
 assert.deepEqual(parseDraftEnvelope({content:{step:1},updated_at:'2026-10-10T00:00:00Z'}),
 {content:{step:1},updated_at:'2026-10-10T00:00:00Z'});
 assert.throws(()=>parseDraftEnvelope({content:'password=abc'}));
 assert.throws(()=>parseDraftEnvelope({content:{},updated_at:'bad'}));
});
const {defaultChildDraft}=require('../dist-contracts/api/childEnrollment.js');
const {parseSavedChildDraft}=require('../dist-contracts/api/privateDrafts.js');
test('incomplete draft can be restored, with unknown unsafe fields discarded',()=>{
 const x=defaultChildDraft();x.name='';
 const res=parseSavedChildDraft({version:1,step:3,draft:{...x,evil:'payload'}});
 assert.equal(res.step,3);assert.equal(res.draft.evil,undefined);assert.equal(res.draft.name,'');
});
test('invalid draft types are rejected before filling UI',()=>{
 assert.throws(()=>parseSavedChildDraft({version:1,step:2,draft:{...defaultChildDraft(),name:{malicious:1}}}));
 assert.throws(()=>parseSavedChildDraft({version:1,step:1,draft:{...defaultChildDraft(),assignments:[null]}}));
});
