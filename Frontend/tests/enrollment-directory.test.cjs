const test=require('node:test');const assert=require('node:assert/strict');
const {asEnrollmentEntries,filterEnrollmentEntries}=require('../dist-contracts/api/enrollmentDirectory.js');
const parent={_id:'a'.repeat(24),name:'  Test Parent  ',phone:'+911234567890'};
test('enrolment directory validates server record identifiers and kind',()=>{
 assert.deepEqual(asEnrollmentEntries('parent',[parent],false),[{id:'a'.repeat(24),name:'Test Parent',kind:'parent',detail:'+911234567890',deleted:false}]);
 assert.throws(()=>asEnrollmentEntries('parent',[{...parent,_id:'../other'}],false));
 assert.throws(()=>asEnrollmentEntries('parent',{},false));
});
test('filtered enrolments retain kind isolation and case-insensitive search',()=>{
 const list=[...asEnrollmentEntries('parent',[parent],false),...asEnrollmentEntries('child',[{_id:'b'.repeat(24),name:'Anna',parent_name:'Test Parent'}],false)];
 assert.equal(filterEnrollmentEntries(list,'parent','tEsT').length,1);
 assert.equal(filterEnrollmentEntries(list,'all','TEST').length,2);
 assert.equal(filterEnrollmentEntries(list,'child','missing').length,0);
});
