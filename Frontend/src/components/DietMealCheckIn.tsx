import React, {useState} from 'react';
import {Alert, Text} from 'react-native';
import {asMessage} from '../api/client';
import {workflows} from '../api/workflowRuntime';
import {data} from '../data/repositories';
import type {DietPlan, Meal} from '../data/domain';
import {centreDate, isScheduled, loggedFor, planCurrent} from '../lib/schedule';
import {useRemote} from '../hooks/useRemote';
import {Action, Empty, InlineError, Input, LoadState, Panel, SectionHeading, Tag, styles} from './Ui';

/** Parent meal completion; no local status is trusted until the server responds. */
export function DietMealCheckIn({plan}:{plan:DietPlan}){
  const logs=useRemote(()=>data.care.mealLogs(plan._id),[plan._id]);
  const [note,setNote]=useState('');
  const [busy,setBusy]=useState('');
  const [error,setError]=useState<string|null>(null);
  const centreDay=centreDate(new Date(),plan.center_utc_offset_seconds);
  const meals=planCurrent(plan)?(plan.meals??[]).filter(m=>isScheduled(m,centreDay)):[];
  const mark=async(meal:Meal)=>{
    const id=meal.meal_id??meal.id;
    if (!id) return;
    setBusy(id);setError(null);
    try{
      await workflows.logMeal(plan._id,id,note);
      setNote('');await logs.reload();
      Alert.alert('Meal recorded','Your centre has received the meal completion for review.');
    }catch(e){setError(asMessage(e));}finally{setBusy('');}
  };
  return <><SectionHeading>Record today's meals</SectionHeading>
    <LoadState loading={logs.loading} error={logs.error} retry={()=>void logs.reload()}>
      {meals.length? <>
        <Input label="Optional meal completion note" value={note} onChange={setNote} multiline/>
        {meals.map((meal,i)=>{
          const id=meal.meal_id??meal.id??'';
          const done=loggedFor(meal,logs.data??[],centreDay,plan.center_utc_offset_seconds);
          return <Panel key={id||i}>
            <Text style={styles.rowTitle}>{meal.name??meal.title??`Meal ${i+1}`}</Text>
            <Text style={styles.small}>{meal.meal_time??meal.time_of_day??''}</Text>
            <Tag tone={done?'green':'amber'}>{done?'Recorded':'Not recorded'}</Tag>
            {!done&&<Action label="Mark meal complete" disabled={!id||note.length>5000} busy={busy===id}
              onPress={()=>Alert.alert('Record meal','Confirm this planned meal was completed?',[
                {text:'Back',style:'cancel'},{text:'Record',onPress:()=>void mark(meal)},
              ])}/>}
          </Panel>;
        })}
        <InlineError message={error}/>
      </> : <Empty title="No meals scheduled today"/>}
    </LoadState>
  </>;
}
