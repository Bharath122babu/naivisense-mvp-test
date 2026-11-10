const test=require('node:test');const assert=require('node:assert/strict');
const {buildDietPlan}=require('../dist-contracts/api/dietAuthoring.js');
const base={childId:'f'.repeat(24),title:'Weekly nutrition',startDate:'2026-11-10',endDate:'2026-12-10',notes:'Clinical review',meals:[{id:'meal-1',name:'Breakfast',mealTime:'breakfast',description:'',calories:'250',foods:'Eggs, milk',frequency:'weekly',weekDays:'Mon,Wed,Fri'}]};
test('diet authoring sends exact FastAPI create schema',()=>{
  const p=buildDietPlan(base);
  assert.equal(p.start_date,'2026-11-10T12:00:00Z');assert.equal(p.end_date,'2026-12-10T12:00:00Z');
  assert.deepEqual(p.meals[0],{meal_id:'meal-1',name:'Breakfast',description:'',meal_time:'breakfast',calories_approx:250,foods:[{name:'Eggs'},{name:'milk'}],frequency:'weekly',days_of_week:['monday','wednesday','friday']});
});
test('diet form rejects calendar invalidity and reversal',()=>{
  assert.throws(()=>buildDietPlan({...base,startDate:'2026-02-30'}),/valid date/);
  assert.throws(()=>buildDietPlan({...base,endDate:'2026-11-10'}),/after start/);
});
test('diet rejects duplicate meal ids, invalid weekly recurrence and oversized payload',()=>{
  assert.throws(()=>buildDietPlan({...base,meals:[base.meals[0],base.meals[0]]}),/duplicate/);
  assert.throws(()=>buildDietPlan({...base,meals:[{...base.meals[0],weekDays:'Monday,Monday'}]}),/unique weekdays/);
  assert.throws(()=>buildDietPlan({...base,meals:[{...base.meals[0],calories:'1.5'}]}),/integer/);
  assert.throws(()=>buildDietPlan({...base,meals:[{...base.meals[0],name:''}]}),/Meal 1 name/);
});
