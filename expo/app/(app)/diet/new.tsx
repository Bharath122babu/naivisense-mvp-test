import React, {useState} from 'react';
import {Alert,Text,View} from 'react-native';
import {useLocalSearchParams,useRouter} from 'expo-router';
import {useAuth} from '../../../src/auth/AuthProvider';
import {api} from '../../../src/api/session';
import {asMessage} from '../../../src/api/client';
import {buildDietPlan,localDay,type DietPlanInput,type MealInput,type MealTime,type MealFrequency} from '../../../src/api/dietAuthoring';
import {Action,Heading,InlineError,Input,Panel,Screen,SectionHeading,Tag,styles} from '../../../src/components/Ui';

function newMeal(index:number):MealInput{return {id:`meal-${index}`,name:'',description:'',mealTime:'breakfast',calories:'0',foods:'',frequency:'daily',weekDays:''};}
export default function AuthorDiet(){
  const {childId,requestId}=useLocalSearchParams<{childId:string;requestId?:string}>();
  const child=typeof childId==='string'?childId:'';
  const {state}=useAuth();const router=useRouter();
  const [form,setForm]=useState<DietPlanInput>(()=>({childId:child,title:'Diet Chart',startDate:localDay(),endDate:localDay(30),notes:'',meals:[newMeal(1)]}));
  const [busy,setBusy]=useState(false),[saved,setSaved]=useState(false),[error,setError]=useState<string|null>(null);
  const [notice,setNotice]=useState<string|null>(null);
  const permitted=state.user?.role==='therapist'||state.user?.role==='dietician';
  // Remount if childId changes: another child's draft must never be reused.
  if(!permitted)return <Screen><Heading title="Access restricted" description="Diet plans may only be authored by assigned clinicians."/></Screen>;
  if(child!==form.childId)return <Screen><Heading title="Record changed" description="Reopen the child's record to start an isolated plan."/></Screen>;
  const change=(patch:Partial<DietPlanInput>)=>setForm(prev=>({...prev,...patch}));
  const modify=(i:number,patch:Partial<MealInput>)=>setForm(prev=>({...prev,meals:prev.meals.map((m,j)=>j===i?{...m,...patch}:m)}));
  async function submit(){
    if(busy||saved)return;
    let payload:ReturnType<typeof buildDietPlan>;
    try{payload=buildDietPlan(form);}catch(e){setError(asMessage(e));return;}
    setError(null);
    Alert.alert('Replace current diet plan?', 'The backend activates this new plan and retires the previous active plan. Confirm the dates, foods and clinical instructions.',[
      {text:'Continue editing',style:'cancel'},
      {text:'Create plan',onPress:()=>void save(payload)},
    ]);
  }
  async function save(payload:ReturnType<typeof buildDietPlan>){
    if(busy||saved)return;
    setBusy(true);setError(null);setNotice(null);
    try{
      await api.post('/diet-plans',payload);
      // Prevent duplicate plan creation after a request-state update failure.
      setSaved(true);
      if(typeof requestId==='string'&&/^[a-f0-9]{24}$/.test(requestId)){
        try{await api.patch(`/diet-requests/${requestId}`,{status:'completed'});}
        catch(e){setNotice(`Diet plan saved, but its request remains open: ${asMessage(e)}. Please update the request separately.`);}
      }
      else setNotice('Diet plan created. Review it in the child record.');
    }catch(e){setError(asMessage(e));}
    finally{setBusy(false);}
  }
  return <Screen><Heading title="Create diet plan" eyebrow="Clinician only" description="Creates a new active plan. The previous active diet plan is retired by the server."/>
    <Input label="Plan title" value={form.title} onChange={title=>change({title})}/>
    <Input label="Start date (YYYY-MM-DD)" value={form.startDate} onChange={startDate=>change({startDate})} autoCapitalize="none"/>
    <Input label="End date (YYYY-MM-DD)" value={form.endDate} onChange={endDate=>change({endDate})} autoCapitalize="none"/>
    <SectionHeading>Meals</SectionHeading>
    {form.meals.map((meal,index)=><Panel key={meal.id}>
      <Text style={styles.sectionTitle}>Meal {index+1}</Text>
      <Input label="Meal name" value={meal.name} onChange={name=>modify(index,{name})}/>
      <Text style={styles.fieldLabel}>Meal time</Text><View style={{flexDirection:'row',flexWrap:'wrap',gap:8}}>
        {(['breakfast','lunch','dinner','snack'] as MealTime[]).map(time=><Action key={time} compact secondary={meal.mealTime!==time} label={time} onPress={()=>modify(index,{mealTime:time})}/>)}
      </View>
      <Input label="Description (optional)" value={meal.description} onChange={description=>modify(index,{description})} multiline/>
      <Input label="Calories (estimated)" keyboardType="numeric" value={meal.calories} onChange={calories=>modify(index,{calories})}/>
      <Input label="Foods (comma-separated)" value={meal.foods} onChange={foods=>modify(index,{foods})} hint="No invented allergies or prescriptions."/>
      <Text style={styles.fieldLabel}>Recurrence</Text><View style={{flexDirection:'row',gap:10}}>
        {(['daily','weekly'] as MealFrequency[]).map(f=><Action key={f} compact secondary={meal.frequency!==f} label={f} onPress={()=>modify(index,{frequency:f})}/>)}
      </View>
      {meal.frequency==='weekly'&&<Input label="Weekdays e.g. Mon,Wed,Fri" value={meal.weekDays} onChange={weekDays=>modify(index,{weekDays})} autoCapitalize="none"/>}
      {form.meals.length>1&&<Action label="Remove meal" danger onPress={()=>change({meals:form.meals.filter(m=>m.id!==meal.id)})}/>}
    </Panel>)}
    <Action secondary label="Add meal" disabled={busy||saved||form.meals.length>=30} onPress={()=>change({meals:[...form.meals,newMeal(Math.max(0,...form.meals.map(m=>Number(m.id.split('-')[1])||0))+1)]})}/>
    <Input label="Clinical notes (optional)" value={form.notes} onChange={notes=>change({notes})} multiline/>
    <InlineError message={error}/>
    {notice&&<Panel><Tag tone="green">Created</Tag><Text style={styles.body}>{notice}</Text></Panel>}
    {!saved&&<Action busy={busy} label="Review and create diet plan" onPress={()=>void submit()}/>}
    {saved&&<Action secondary label="Return to child record" onPress={()=>router.replace({pathname:'/(app)/child/[id]',params:{id:child}})}/>}
  </Screen>;
}
