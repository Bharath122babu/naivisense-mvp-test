/** Pure, strict request construction for the FastAPI /diet-plans create endpoint.
 * Never persist a clinical draft to an unencrypted client store.
 */
export type MealTime = 'breakfast'|'lunch'|'dinner'|'snack';
export type MealFrequency = 'daily'|'weekly';
export interface MealInput {
  id: string; name: string; description: string; mealTime: MealTime;
  calories: string; foods: string; frequency: MealFrequency; weekDays: string;
}
export interface DietPlanInput {
  childId: string; title: string; startDate: string; endDate: string;
  notes: string; meals: MealInput[];
}
const ID=/^[a-f0-9]{24}$/;
const DATE=/^\d{4}-\d{2}-\d{2}$/;
const DAYS:Record<string,string>={mon:'monday',tue:'tuesday',wed:'wednesday',thu:'thursday',fri:'friday',sat:'saturday',sun:'sunday',monday:'monday',tuesday:'tuesday',wednesday:'wednesday',thursday:'thursday',friday:'friday',saturday:'saturday',sunday:'sunday'};
function field(s:string,max:number,label:string,required=true){
  const value=s.trim();
  if((required&&!value)||value.length>max)throw Error(`${label} must contain ${required?'1–':'0–'}${max} characters.`);
  return value;
}
function day(value:string,label:string){
  if(!DATE.test(value))throw Error(`${label} must be YYYY-MM-DD.`);
  const parts = value.split('-').map(Number);
  const y = parts[0] ?? 0;
  const m = parts[1] ?? 0;
  const d = parts[2] ?? 0;
  const date=new Date(Date.UTC(y,m-1,d));
  if(y<2020||y>2100||date.getUTCFullYear()!==y||date.getUTCMonth()+1!==m||date.getUTCDate()!==d)throw Error(`${label} is not a valid date.`);
  // Explicit timestamp; FastAPI normalizes timezone-aware values to UTC.
  return `${value}T12:00:00Z`;
}
export function buildDietPlan(input:DietPlanInput){
  if(!ID.test(input.childId))throw Error('Invalid child. Reopen the record.');
  const start=day(input.startDate,'Start date');const end=day(input.endDate,'End date');
  if(end<=start)throw Error('End date must be after start date.');
  if(!Array.isArray(input.meals)||input.meals.length<1||input.meals.length>30)throw Error('Include 1–30 meals.');
  const seen=new Set<string>();
  const meals=input.meals.map((item,index)=>{
    const mealId=field(item.id,80,'Meal identifier');
    if(!/^[a-zA-Z0-9_-]+$/.test(mealId)||seen.has(mealId))throw Error(`Meal ${index+1} has an invalid or duplicate ID.`);
    seen.add(mealId);
    if(!(['breakfast','lunch','dinner','snack'] as string[]).includes(item.mealTime))throw Error('Choose a valid meal time.');
    if(!(['daily','weekly'] as string[]).includes(item.frequency))throw Error('Choose a valid recurrence.');
    if(!/^\d{1,5}$/.test(item.calories.trim())||Number(item.calories)>10000)throw Error(`Meal ${index+1} calories must be an integer 0–10000.`);
    const foods=item.foods.split(',').map(x=>x.trim()).filter(Boolean);
    if(foods.length>50||foods.some(f=>f.length>200))throw Error(`Meal ${index+1} has too many or oversized foods.`);
    const days=item.frequency==='weekly' ? item.weekDays.split(',').map(s=>DAYS[s.trim().toLowerCase()]) : [];
    if(item.frequency==='weekly'&&(!days.length||days.length>7||days.some(d=>!d)||new Set(days).size!==days.length))throw Error(`Meal ${index+1} requires unique weekdays, e.g. Mon,Wed,Fri.`);
    return {
      meal_id:mealId,name:field(item.name,200,`Meal ${index+1} name`),
      description:field(item.description,3000,'Meal description',false),
      meal_time:item.mealTime,calories_approx:Number(item.calories),
      foods:foods.map(name=>({name})),frequency:item.frequency,days_of_week:days,
    };
  });
  return {
    child_id:input.childId,title:field(input.title,200,'Plan title'),
    start_date:start,end_date:end,notes:field(input.notes,5000,'Notes',false),meals,
  };
}
export function localDay(addDays=0){
  const now=new Date();now.setDate(now.getDate()+addDays);
  const d=(n:number)=>String(n).padStart(2,'0');
  return `${now.getFullYear()}-${d(now.getMonth()+1)}-${d(now.getDate())}`;
}
