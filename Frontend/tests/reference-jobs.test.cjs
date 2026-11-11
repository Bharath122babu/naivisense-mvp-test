const test=require('node:test');const assert=require('node:assert/strict');
const {buildReferenceJob,parseReferenceJob,parseReferencePage,referenceRetryPath}=require('../dist-contracts/api/referenceJobs.js');
const id='a'.repeat(24);
const job={_id:id,title:'Reviewed clinical guidance',status:'failed',attempts:2,error_code:'RETRYABLE',document_id:null};
test('reference-job requests include exact backend audience/category and reject unsafe input',()=>{
 assert.deepEqual(buildReferenceJob('  reviewed  ','0123456789', 'clinical'),{
 title:'reviewed',content:'0123456789',audience:'clinical',category:'general'});
 assert.throws(()=>buildReferenceJob('t','short','clinical'));
 assert.throws(()=>buildReferenceJob('t','abcdefghij','world'));
});
test('reference jobs parse server response and validate retry identifiers',()=>{
 const out=parseReferenceJob(job);assert.equal(out.status,'failed');
 assert.equal(referenceRetryPath(id),`/rag/jobs/${id}/retry`);
 assert.throws(()=>referenceRetryPath('../../other'));
 assert.throws(()=>parseReferenceJob({...job,status:'unknown'}));
});
test('reference-page cursor is monotonic and bounded',()=>{
 assert.deepEqual(parseReferencePage([job],'25',0).nextOffset,25);
 assert.equal(parseReferencePage([job],null,25).nextOffset,null);
 assert.throws(()=>parseReferencePage([job],'0',0));
 assert.throws(()=>parseReferencePage([job],'100000000',0));
});
