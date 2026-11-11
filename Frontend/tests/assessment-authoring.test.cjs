const test=require('node:test');const assert=require('node:assert/strict');
const {ASSESSMENT_DOMAINS}=require('../dist-contracts/data/assessmentCatalog.js');
const {buildAssessment}=require('../dist-contracts/api/assessmentAuthoring.js');
const child='e'.repeat(24);
test('assessment catalog mirrors fifteen Flutter domains with unique item keys',()=>{
  assert.equal(ASSESSMENT_DOMAINS.length,15);
  assert.equal(new Set(ASSESSMENT_DOMAINS.map(d=>d.key)).size,15);
  assert.equal(ASSESSMENT_DOMAINS.reduce((sum,d)=>sum+d.items.length,0),166);
  for(const d of ASSESSMENT_DOMAINS){assert.ok(d.items.length);assert.equal(new Set(d.items.map(x=>x.key)).size,d.items.length);}
});
test('assessment sends original Flutter nested shape and separates zero from unanswered',()=>{
  const answer={attention:{eye_contact:{score:0}},behavioral:{tantrums:{present:false}},sensory:{auditory:{pattern:'typical'}}};
  const p=buildAssessment(child,'monthly',answer,'Reviewed');
  assert.deepEqual(p,{child_id:child,assessment:{type:'monthly',domain_data:answer,general_notes:'Reviewed',is_complete:true}});
});
test('assessment rejects unsupported items, score overflow and empty submissions',()=>{
  assert.throws(()=>buildAssessment(child,'initial',{},''),/at least one/);
  assert.throws(()=>buildAssessment(child,'initial',{attention:{unknown:{score:2}}},''),/Invalid item/);
  assert.throws(()=>buildAssessment(child,'initial',{attention:{eye_contact:{score:4}}},''),/0–3/);
  assert.throws(()=>buildAssessment(child,'initial',{behavioral:{tantrums:{present:true,intensity:10}}},''),/intensity/);
  assert.throws(()=>buildAssessment(child,'initial',{sensory:{auditory:{pattern:'invalid'}}},''),/Invalid item|pattern/);
});
