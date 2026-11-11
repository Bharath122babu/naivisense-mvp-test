const test = require('node:test');
const assert = require('node:assert/strict');
const {buildMemberPayload, memberCreatePath, normalizeMemberPhone, validateSlots, isUsableInvite} = require('../dist-contracts/api/memberEnrollment.js');
const staff = { qualification:'MSc Speech Therapy', yearsExperience:'4', licenseNumber:'REG-4', certifications:'CPD, CPR',
 conditions:'Autism, Speech delay', methods:'Speech', ageGroups:'Child', workplaceType:'clinic',organizationName:'Centre',duration:'45',
 slots:[{day:1,from_time:'09:00',to_time:'17:00',mode:'offline'}]};
test('parent enrollment matches server contract with no password, Indian phone normalized', () => {
 const d=buildMemberPayload({role:'parent',name:' Mary Kumar ',phone:'9876543210',email:'MARY@example.com'});
 assert.deepEqual(d,{name:'Mary Kumar',phone:'+919876543210',email:'mary@example.com'});
 assert.equal(memberCreatePath('parent'),'/users/parents');
 assert.equal(Object.hasOwn(d,'password'), false);
});
test('staff role routes to staff endpoint; exact slot shape and bounded experience', () => {
 const d=buildMemberPayload({role:'dietician',name:'Dr Example',phone:'+919876543210',email:'',staff});
 assert.equal(memberCreatePath('dietician'),'/users/staff');
 assert.equal(d.role,'dietician');
 assert.deepEqual(d.available_slots,[{day:1,from_time:'09:00',to_time:'17:00',mode:'offline'}]);
 assert.deepEqual(d.available_days,[1]);
 assert.equal(d.session_duration,45);
 assert.ok(!('password' in d));
});
test('reject invalid slot, phone, duplicate, and non-integer numeric fields', () => {
 assert.throws(()=>normalizeMemberPhone('12345'));
 assert.throws(()=>validateSlots([{day:7,from_time:'09:00',to_time:'17:00',mode:'offline'}]));
 assert.throws(()=>validateSlots([staff.slots[0],staff.slots[0]]));
 assert.throws(()=>buildMemberPayload({role:'therapist',name:'Clinician',phone:'9876543210',email:'',staff:{...staff,yearsExperience:'4.5'}}));
});
test('private invitation URL must be HTTPS',()=>{
 assert.equal(isUsableInvite('https://example.org/invite/abc'),true);
 assert.equal(isUsableInvite('http://example.org/invite/abc'),false);
 assert.equal(isUsableInvite('javascript:alert(1)'),false);
});
