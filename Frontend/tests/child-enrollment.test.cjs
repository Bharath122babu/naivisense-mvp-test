const test=require('node:test');const assert=require('node:assert/strict');
const {defaultChildDraft,buildChildEnrollment,validateAssignments,validateChildDate}=require('../dist-contracts/api/childEnrollment.js');
const ID='a'.repeat(24);const therapistId='b'.repeat(24);
function example(){let x=defaultChildDraft();x.name=' A Child ';x.dob='2018-08-11';x.parentId=ID;x.diagnosis='Autism';x.targets='Speech';x.guardianName='Verified guardian';x.guardianConfirmed=true;x.assignments=[{therapist_id:therapistId,therapy_type:'speech',schedule:[{enrollment_mode:'offline',days:[1,3],from_time:'09:00',to_time:'10:00'}]}];return x;}
test('valid child create includes required care contexts and verified consent',()=>{
 const p=buildChildEnrollment(example(),{now:new Date('2026-11-09T12:00:00Z')});
 assert.equal(p.name,'A Child');assert.equal(p.parent_id,ID);
 assert.deepEqual(p.diagnosis,['Autism']);assert.equal(p.consent_record.confirmed,true);
 assert.equal(p.consent_record.given_at,'2026-11-09T12:00:00.000Z');
 assert.equal(p.therapists[0].schedule[0].enrollment_mode,'offline');
});
test('editing requires revision, preserves guardian consent and refuses blind overwrites',()=>{
 const draft=example();assert.throws(()=>buildChildEnrollment(draft,{editing:true}),/revision/i);
 const p=buildChildEnrollment(draft,{editing:true,expectedVersion:'2026-09-01T09:20:00+00:00'});
 assert.equal(p.expected_edit_version,'2026-09-01T09:20:00+00:00');assert.equal('consent_record' in p,false);
});
test('reject missing consent for create, missing assignments, invalid time and duplicate',()=>{
 let d=example();d.guardianConfirmed=false;assert.throws(()=>buildChildEnrollment(d),/consent/);
 d=example();d.assignments=[];assert.throws(()=>buildChildEnrollment(d),/therapist/);
 d=example();d.assignments[0].schedule[0].from_time='10:00';assert.throws(()=>buildChildEnrollment(d),/Schedule/);
 d=example();d.assignments.push(d.assignments[0]);assert.throws(()=>buildChildEnrollment(d),/Duplicate/);
});
test('validating dates rejects impossible and future dates',()=>{
 assert.throws(()=>validateChildDate('2024-02-30'),/valid/);
 assert.throws(()=>validateChildDate('2099-01-01'),/valid/);
 assert.equal(validateChildDate('2020-02-29'),'2020-02-29');
});
