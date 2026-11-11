const test=require('node:test');const assert=require('node:assert/strict');
const {parseProgressReport,progressDateRange}=require('../dist-contracts/api/progressReports.js');
const id='a'.repeat(24);
const value={child_id:id,sessions_by_week:[{year:2026,week:45,week_label:'2026-W45',
total:5,completed:3,avg_attention:8,avg_communication:null,avg_motor:6,avg_behavior:10}],
compliance:{total_logged:10,approved:7,percentage:70},compliance_measure:'approved_share_of_recorded_logs'};
test('progress report correctly aggregates weekly sessions and domain means',()=>{
 const out=parseProgressReport(value,id);
 assert.equal(out.totalSessions,5);assert.equal(out.completedSessions,3);
 assert.equal(out.weeks[0].avgOverall,8);assert.equal(out.compliancePct,70);
});
test('progress report rejects cross-child or implausible clinical data',()=>{
 assert.throws(()=>parseProgressReport(value,'b'.repeat(24)));
 assert.throws(()=>parseProgressReport({...value,compliance:{total_logged:2,approved:7,percentage:70}},id));
 assert.throws(()=>parseProgressReport({...value,sessions_by_week:[{...value.sessions_by_week[0],avg_attention:15}]},id));
});
test('progress range is stable around the supplied local day',()=>{
 const day=new Date(2026,10,10,13,30);
 assert.deepEqual(progressDateRange(day),{from:'2026-10-11',to:'2026-11-10'});
 assert.throws(()=>progressDateRange(new Date('invalid')));
});
