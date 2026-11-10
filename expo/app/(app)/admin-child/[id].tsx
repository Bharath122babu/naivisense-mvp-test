import React, {useState} from 'react';
import {Pressable, Text, View} from 'react-native';
import {useLocalSearchParams,useRouter} from 'expo-router';
import {useAuth} from '../../../src/auth/AuthProvider';
import {ApiError} from '../../../src/api/client';
import {data} from '../../../src/data/repositories';
import {summarizeChildRecords} from '../../../src/api/childReport';
import {useRemote} from '../../../src/hooks/useRemote';
import {childAge,recordId,sessionCentreDate,type Child,type Session,type HomePlan,type DietPlan} from '../../../src/data/domain';
import {Action,Empty,Heading,Labeled,LoadState,Panel,RecordRow,Screen,SectionHeading,Tag,styles} from '../../../src/components/Ui';
import {color} from '../../../src/theme/tokens';
const tabs=['Overview','Progress','Plans','History & Alerts'] as const;
type Tab=typeof tabs[number];
async function maybe<T>(call:()=>Promise<T>):Promise<T|null>{return call().catch(e=>{if(e instanceof ApiError&&e.status===404)return null;throw e;});}
export default function CentreChildClinicalReport(){
 const router=useRouter();const {id:raw}=useLocalSearchParams<{id:string}>();const {state}=useAuth();
 const id=typeof raw==='string'&&/^[a-f\d]{24}$/i.test(raw)?raw:'';
 const allowed=state.user?.role==='center_head';const [tab,setTab]=useState<Tab>('Overview');
 const child=useRemote<Child|null>(()=>allowed&&id?data.children.one(id):Promise.resolve(null),[id,allowed]);
 const sessions=useRemote<Session[]>(()=>allowed&&id?data.sessions.list(id):Promise.resolve([]),[id,allowed]);
 const alerts=useRemote<Record<string,unknown>[]>(()=>allowed&&id?data.care.alerts(id):Promise.resolve([]),[id,allowed]);
 const assessments=useRemote<Record<string,unknown>[]>(()=>allowed&&id?data.care.assessment(id):Promise.resolve([]),[id,allowed]);
 const home=useRemote<HomePlan|null>(()=>allowed&&id?maybe(()=>data.care.homePlan(id)):Promise.resolve(null),[id,allowed]);
 const diet=useRemote<DietPlan|null>(()=>allowed&&id?maybe(()=>data.care.dietPlan(id)):Promise.resolve(null),[id,allowed]);
 if(!allowed)return <Screen><Heading title="Child clinical report"/><Empty title="Centre head authorization required"/></Screen>;
 if(!id)return <Screen><Heading title="Child clinical report"/><Empty title="Invalid child record"/></Screen>;
 let summary: ReturnType<typeof summarizeChildRecords>|null=null;
 let summaryError:string|null=null;
 try {
   if(sessions.data&&alerts.data&&assessments.data)summary=summarizeChildRecords(sessions.data,alerts.data,assessments.data);
 } catch {summaryError='The server returned invalid clinical report records. Reload instead of relying on partial counts.';}
 const refresh=()=>void Promise.all([child.reload(),sessions.reload(),alerts.reload(),assessments.reload(),home.reload(),diet.reload()]);
 return <Screen><Heading title={child.data?.name||'Child clinical report'} eyebrow="Centre head · clinical record"
  description="Live, centre-authorised records. Counts are operational indicators, not treatment-outcome claims."/>
  <Action secondary label="Back to child profile" onPress={()=>router.push({pathname:'/(app)/child/[id]',params:{id}})}/>
  <Action secondary label="Refresh all records" onPress={refresh}/>
  <View style={{flexDirection:'row',flexWrap:'wrap',marginBottom:16}}>{tabs.map(value=><Pressable key={value}
    accessibilityRole="tab" accessibilityState={{selected:tab===value}} onPress={()=>setTab(value)}
    style={{padding:11,margin:3,borderRadius:8,backgroundColor:tab===value?color.primary:color.primaryPale}}>
    <Text style={{color:tab===value?'white':color.primary,fontWeight:'700'}}>{value}</Text></Pressable>)}</View>
  <LoadState loading={child.loading} error={child.error} retry={()=>void child.reload()}>
    {child.data&&<Panel><Labeled label="Child" value={child.data.name}/>
      <Labeled label="Age" value={childAge(child.data)===null?'Not recorded':String(childAge(child.data))}/>
      <Labeled label="Severity" value={child.data.severity??'Not recorded'}/>
      <Labeled label="Diagnosis" value={Array.isArray(child.data.diagnosis)?child.data.diagnosis.join(', '):child.data.diagnosis??'Not recorded'}/>
    </Panel>}
  </LoadState>
  {tab==='Overview'&&<><SectionHeading>Care snapshot</SectionHeading>
    <LoadState loading={sessions.loading||alerts.loading||assessments.loading} error={sessions.error||alerts.error||assessments.error||summaryError} retry={refresh}>
      {summary&&<Panel><Labeled label="Completed sessions" value={String(summary.completedSessions)}/>
        <Labeled label="Upcoming sessions" value={String(summary.upcomingSessions)}/>
        <Labeled label="Total sessions" value={String(summary.totalSessions)}/>
        <Labeled label="Recorded assessments" value={String(summary.assessmentCount)}/>
        <Labeled label="Recorded alerts" value={String(summary.alertCount)}/></Panel>}
    </LoadState>
    <Action label="Open clinical AI for this child" secondary onPress={()=>router.push({pathname:'/(app)/workspace',params:{childId:id}})}/>
    <Action label="View reporting trends" secondary onPress={()=>router.push({pathname:'/(app)/report/[id]',params:{id}})}/>
  </>}
  {tab==='Progress'&&<><SectionHeading>Clinical assessment records</SectionHeading>
    <LoadState loading={assessments.loading} error={assessments.error} retry={()=>void assessments.reload()}>
      {assessments.data?.length?assessments.data.map((a,i)=><Panel key={recordId(a)||i}>
        <RecordRow title={String(a.title??a.assessment_type??a.type??'Assessment')}
          description={String(a.created_at??a.date??'Recorded assessment')}/>
        {!!recordId(a)&&<Action secondary compact label="View assessment" onPress={()=>router.push({pathname:'/(app)/assessment/[id]',params:{id:recordId(a)}})}/>}</Panel>):<Empty title="No assessments found"/>}
    </LoadState>
    <Action secondary label="Open 30-day progress report" onPress={()=>router.push({pathname:'/(app)/report/[id]',params:{id}})}/>
  </>}
  {tab==='Plans'&&<><SectionHeading>Current care plans</SectionHeading>
    <LoadState loading={home.loading} error={home.error} retry={()=>void home.reload()}>
      {home.data?<Panel><Tag>Home plan</Tag><Labeled label="Title" value={home.data.title}/>
        <Labeled label="Tasks" value={String(home.data.tasks?.length??0)}/></Panel>:<Empty title="No active home plan"/>}</LoadState>
    <LoadState loading={diet.loading} error={diet.error} retry={()=>void diet.reload()}>
      {diet.data?<Panel><Tag>Diet plan</Tag><Labeled label="Title" value={diet.data.title??'Diet plan'}/>
        <Labeled label="Meals" value={String(diet.data.meals?.length??0)}/></Panel>:<Empty title="No active diet plan"/>}</LoadState>
    <Action secondary label="Open complete care plan" onPress={()=>router.push({pathname:'/(app)/child/[id]',params:{id}})}/>
  </>}
  {tab==='History & Alerts'&&<><SectionHeading>Session history</SectionHeading>
    <LoadState loading={sessions.loading} error={sessions.error} retry={()=>void sessions.reload()}>
      {sessions.data?.length?sessions.data.map(item=><Panel key={item._id}>
        <RecordRow title={item.therapy_type??item.session_type??'Therapy session'}
          description={`${item.status??'Status unknown'} · ${sessionCentreDate(item)}`}
          onPress={()=>router.push({pathname:'/(app)/session/[id]',params:{id:item._id}})}/></Panel>):<Empty title="No sessions found"/>}
    </LoadState>
    <SectionHeading>Alerts</SectionHeading>
    <LoadState loading={alerts.loading} error={alerts.error} retry={()=>void alerts.reload()}>
      {alerts.data?.length?alerts.data.map((a,i)=><Panel key={recordId(a)||i}>
        <RecordRow title={String(a.type??a.title??'Clinical alert')}
          description={String(a.status??a.severity??'Recorded alert')}/></Panel>):<Empty title="No alerts found"/>}</LoadState>
  </>}
 </Screen>;
}
