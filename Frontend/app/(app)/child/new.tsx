import React, {useEffect, useMemo, useState} from 'react';
import {Pressable, Switch, Text, View} from 'react-native';
import {useLocalSearchParams, useRouter} from 'expo-router';
import {api} from '../../../src/api/session';
import {useAuth} from '../../../src/auth/AuthProvider';
import {asMessage} from '../../../src/api/client';
import {childDraftKey, privateDraftPath, parseDraftEnvelope, parseSavedChildDraft} from '../../../src/api/privateDrafts';
import {buildChildEnrollment, defaultChildDraft, type ChildEnrollmentDraft,
  type ChildGender, type ChildSeverity, type ChildAssignment, type TherapyType, type ChildSchedule} from '../../../src/api/childEnrollment';
import {recordId} from '../../../src/data/domain';
import {useRemote} from '../../../src/hooks/useRemote';
import {Action, AppHeader, ConfirmationDialog, Empty, Heading, InlineError, Input, LoadState, NoticeBanner, Panel, Screen, SectionHeading, Tag, styles} from '../../../src/components/Ui';
import {color, colors, radius} from '../../../src/theme/tokens';
import {useSafeBack} from '../../../src/navigation/back';

const DAYS=['Sun','Mon','Tue','Wed','Thu','Fri','Sat'];
const TYPES:TherapyType[]=['speech','ot','behavior','special_ed','physical','social_skills','sensory_integration','aba'];
const STEPS=['Identity','Clinical needs','Care context','Therapy timetable','Goals & consent','Review'];
type RecordRow=Record<string,unknown>;
const unpack=(v:unknown):Record<string,unknown>=>v&&typeof v==='object'&&!Array.isArray(v)?v as Record<string,unknown>:{};
const csv=(v:unknown):string=>Array.isArray(v)?v.map(String).join(', '):'';
const truth=(v:unknown)=>v===true;
const choice=(raw:unknown,values:readonly string[],fallback:string):string=>values.includes(String(raw))?String(raw):fallback;
const scheduleDefaults=():ChildSchedule=>({enrollment_mode:'offline',days:[1],from_time:'09:00',to_time:'10:00'});
function draftFromRow(raw:RecordRow):ChildEnrollmentDraft {
  const d=defaultChildDraft();const medical=unpack(raw.medical);const prev=unpack(raw.previous_therapy);
  const functional=unpack(raw.functional_baseline);const home=unpack(raw.home_context);const goals=unpack(raw.goals);const consent=unpack(raw.consent_record);
  return {...d,name:String(raw.name??''),nickname:String(raw.nickname??''),dob:String(raw.dob??'').slice(0,10),
    gender:choice(raw.gender,['boy','girl','other'],'boy') as ChildGender,
    severity:choice(raw.severity,['mild','moderate','severe'],'mild') as ChildSeverity,
    parentId:recordId(raw.parent_id),diagnosis:csv(raw.diagnosis),targets:csv(raw.therapy_targets),concerns:csv(raw.primary_concerns),
    assignments:Array.isArray(raw.therapists)?raw.therapists.map(t=>{
      const a=unpack(t);const existing=Array.isArray(a.schedule)?a.schedule.map(s=>{
        const x=unpack(s);return {enrollment_mode:x.enrollment_mode==='online'?'online':'offline',
          days:Array.isArray(x.days)?x.days.map(Number):[1],from_time:String(x.from_time??'09:00'),
          to_time:String(x.to_time??'10:00')} as ChildSchedule;
      }):[];
      return {therapist_id:recordId(a.therapist_id),therapy_type:String(a.therapy_type??'speech') as TherapyType,
        schedule:existing.length?existing:[scheduleDefaults()]} as ChildAssignment;
    }):[],
    medical:{birth_history:choice(medical.birth_history,['normal','premature','complications'],'normal'),
      milestones_delay:truth(medical.milestones_delay),hearing_issues:truth(medical.hearing_issues),vision_issues:truth(medical.vision_issues),
      current_medications:csv(medical.current_medications)},
    previous:{had_therapy:truth(prev.had_therapy),types:csv(prev.types),duration_months:String(prev.duration_months??0),progress_noted:String(prev.progress_noted??'')},
    functional:{communication_level:choice(functional.communication_level,['non_verbal','single_words','phrases','sentences'],'non_verbal'),
      attention_span_mins:String(functional.attention_span_mins??0),social_interaction:choice(functional.social_interaction,['avoids','parallel','interactive'],'avoids'),
      motor_skills:choice(functional.motor_skills,['low','medium','age_appropriate'],'low'),
      behavior_pattern:choice(functional.behavior_pattern,['calm','challenging','mixed'],'calm')},
    home:{primary_caregiver:String(home.primary_caregiver??''),screen_time_hours:String(home.screen_time_hours??0),
      play_type:choice(home.play_type,['alone','guided','group'],'guided'),parent_involvement:choice(home.parent_involvement,['low','medium','high'],'medium')},
    goals:{priorities:csv(goals.priorities),timeline_months:String(goals.timeline_months??6)},
    guardianName:String(consent.given_by??''),guardianConfirmed:false,allowExternalAI:truth(consent.allow_external_ai),
  };
}
function Choices<T extends string>({label,selected,options,onChange}:{label:string;selected:T;options:readonly T[];onChange:(v:T)=>void}){
  return <View style={{marginBottom:14}}><Text style={styles.fieldLabel}>{label}</Text><View style={{flexDirection:'row',flexWrap:'wrap'}}>
    {options.map(option=><Pressable key={option} accessibilityRole="radio" accessibilityState={{checked:selected===option}}
      onPress={()=>onChange(option)} style={{padding:9,margin:3,borderRadius:radius.sm,backgroundColor:selected===option?colors.primary:colors.primaryPale}}>
      <Text style={{color:selected===option?colors.textInverse:colors.primary}}>{option.replace(/_/g,' ')}</Text>
    </Pressable>)}
  </View></View>;
}
function Toggle({label,value,onChange}:{label:string;value:boolean;onChange:(next:boolean)=>void}){
  return <View style={{flexDirection:'row',alignItems:'center',justifyContent:'space-between',paddingVertical:7}}>
    <Text style={[styles.rowTitle,{flex:1}]}>{label}</Text><Switch accessibilityLabel={label} value={value} onValueChange={onChange}/>
  </View>;
}
export default function ChildEnrollment(){
  const params=useLocalSearchParams<{id?:string}>();const editId=typeof params.id==='string'?params.id:'';
  const {state}=useAuth();const router=useRouter();const goBack=useSafeBack();
  const [step,setStep]=useState(0);const [draft,setDraft]=useState<ChildEnrollmentDraft>(defaultChildDraft);
  const [editVersion,setEditVersion]=useState('');const [busy,setBusy]=useState(false);
  const [error,setError]=useState<string|null>(null);const [finished,setFinished]=useState(false);const [warning,setWarning]=useState('');
  const parents=useRemote<RecordRow[]>(()=>state.user?.role==='center_head'?api.get('/users/staff',{role:'parent'}):Promise.resolve([]),[]);
  const therapists=useRemote<RecordRow[]>(()=>state.user?.role==='center_head'?api.get('/users/staff',{role:'therapist'}):Promise.resolve([]),[]);
  const leaders=useRemote<RecordRow[]>(()=>state.user?.role==='center_head'?api.get('/users/staff',{role:'lead_therapist'}):Promise.resolve([]),[]);
  const current=useRemote<RecordRow|null>(()=>editId?api.get(`/children/${encodeURIComponent(editId)}`):Promise.resolve(null),[editId]);
  const staff=useMemo(()=>[...(therapists.data??[]),...(leaders.data??[])],[therapists.data,leaders.data]);
  const key=childDraftKey(editId);
  const serverDraft=useRemote(()=>api.get<unknown>(privateDraftPath(key)),[key]);
  const [draftError,setDraftError]=useState<string|null>(null);const [draftNotice,setDraftNotice]=useState<string|null>(null);const [savingDraft,setSavingDraft]=useState(false);
  const [confirmKind,setConfirmKind]=useState<'resume'|'discard'|'submit'|null>(null);
  const [pendingRestoredDraft,setPendingRestoredDraft]=useState<{draft:ChildEnrollmentDraft;step:number}|null>(null);
  useEffect(()=>{
    if(!editId||!current.data)return;
    setDraft(draftFromRow(current.data));setEditVersion(String(current.data.updated_at??''));
    setStep(0);setError(null);
  },[editId,current.data]);
  const patch=<K extends keyof ChildEnrollmentDraft>(key:K,value:ChildEnrollmentDraft[K])=>setDraft(d=>({...d,[key]:value}));
  const nested=<K extends 'medical'|'previous'|'functional'|'home'|'goals'>(group:K,key:keyof ChildEnrollmentDraft[K],value:unknown)=>
    setDraft(d=>({...d,[group]:{...d[group],[key]:value}}));
  const updateAssignment=(i:number,changes:Partial<ChildAssignment>)=>setDraft(d=>({...d,assignments:d.assignments.map((a,j)=>j===i?{...a,...changes}:a)}));
  const updateSchedule=(i:number,changes:Partial<ChildSchedule>)=>setDraft(d=>({...d,assignments:d.assignments.map((a,j)=>j===i?{
    ...a,schedule:[{...(a.schedule[0]??scheduleDefaults()),...changes}]}:a)}));
  function goNext(){setError(null);setStep(i=>Math.min(STEPS.length-1,i+1));}
  async function savePrivateDraft(){
    if(savingDraft||busy)return;setSavingDraft(true);setDraftError(null);setDraftNotice(null);
    try{
      const envelope=serverDraft.data?parseDraftEnvelope(serverDraft.data):{content:null,updated_at:undefined};
      await api.put(privateDraftPath(key),{content:{version:1,step,draft},
        ...(envelope.updated_at?{expected_edit_version:envelope.updated_at}:{})});
      await serverDraft.reload();setDraftNotice('The unfinished form is encrypted on your centre server, scoped to your account.');
    }catch(e){setDraftError(asMessage(e));}finally{setSavingDraft(false);}
  }
  function resumePrivateDraft(){
    try{
      const envelope=parseDraftEnvelope(serverDraft.data);
      if(!envelope.content){setDraftError('No saved draft exists for this record.');return;}
      const restored=parseSavedChildDraft(envelope.content);
      setPendingRestoredDraft(restored);
      setConfirmKind('resume');
    }catch(e){setDraftError(asMessage(e));}
  }
  function discardPrivateDraft(){
    setConfirmKind('discard');
  }
  async function confirmDiscardDraft(){
    setConfirmKind(null);
    setDraftError(null);setDraftNotice(null);
    try{await api.delete(privateDraftPath(key));await serverDraft.reload();setDraftNotice('Saved private draft deleted from your account.');}
    catch(e){setDraftError(asMessage(e));}
  }

  async function submit(){if(busy||finished)return;setConfirmKind(null);setBusy(true);setError(null);
    try{
      const payload=buildChildEnrollment(draft,{editing:!!editId,expectedVersion:editVersion});
      const result=editId?await api.patch<RecordRow>(`/children/${encodeURIComponent(editId)}`,payload):
        await api.post<RecordRow>('/children',payload);
      let nextWarning=String(unpack(result.recurrence).warning??'');
      try{await api.delete(privateDraftPath(key));}catch{nextWarning+=(nextWarning?'\n':'')+'The old private draft could not be cleared. Remove it from the draft controls before reusing this form.';}
      setWarning(nextWarning);setFinished(true);
    }catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  if(state.user?.role!=='center_head')return <Screen><AppHeader title="Child Enrolment" onBack={goBack}/><Heading title="Child enrollment"/><Empty title="Centre head authorization required"/></Screen>;
  if(finished)return <Screen><AppHeader title={editId?'Child Updated':'Child Enrolled'} onBack={goBack}/><Heading title={editId?'Child updated':'Child enrolled'}/><Panel>
    <Tag tone="green">Saved to centre</Tag><Text style={[styles.body,{marginVertical:12}]}>The server is authoritative for assigned therapy, scheduling, and clinical data.</Text>
    {warning?<><Tag tone="amber">Scheduling requires attention</Tag><Text style={styles.body}>{warning}</Text></>:null}
    <Action label="Return to children" onPress={()=>router.replace('/(app)/children')}/>
  </Panel></Screen>;
  const loading=parents.loading||therapists.loading||leaders.loading||(!!editId&&current.loading);
  const loadError=parents.error||therapists.error||leaders.error||(editId?current.error:null);
  return <Screen><AppHeader title={editId?'Edit Child Intake':'Child Enrolment'} subtitle="Centre Registration" onBack={goBack}/><Heading eyebrow="Centre enrollment" title={editId?'Edit child intake':'Enroll child'}
    description="Review every step. This saves a clinical record and may generate therapy bookings."/>
    <LoadState loading={loading} error={loadError} retry={()=>void Promise.all([parents.reload(),therapists.reload(),leaders.reload(),current.reload()])}>
      <Panel><Text style={styles.rowTitle}>Private form recovery</Text>
        <Text style={styles.small}>Only saved to the encrypted FastAPI server. Saving does not submit clinical data.</Text>
        <Action secondary label="Save private draft" busy={savingDraft} onPress={()=>void savePrivateDraft()}/>
        <Action secondary label="Resume saved draft" disabled={!serverDraft.data||serverDraft.loading}
          onPress={resumePrivateDraft}/>
        <Action danger compact label="Delete saved draft" disabled={!serverDraft.data||serverDraft.loading} onPress={discardPrivateDraft}/>
        <InlineError message={draftError||serverDraft.error}/>
        {draftNotice?<NoticeBanner tone="teal" title="Private draft" message={draftNotice}/>:null}
      </Panel>
      <Text style={[styles.small,{marginBottom:14}]}>Step {step+1} of {STEPS.length}: {STEPS[step]}</Text>
      {step===0&&<Panel><SectionHeading>Child identity</SectionHeading>
        <Input label="Child name" value={draft.name} onChange={v=>patch('name',v)}/>
        <Input label="Nickname (optional)" value={draft.nickname} onChange={v=>patch('nickname',v)}/>
        <Input label="Date of birth (YYYY-MM-DD)" value={draft.dob} onChange={v=>patch('dob',v)} hint="Use the child's date of birth. Future dates are rejected."/>
        <Choices label="Gender" selected={draft.gender} options={['boy','girl','other'] as const} onChange={v=>patch('gender',v)}/>
        <SectionHeading>Parent / guardian account</SectionHeading>
        {!parents.data?.length?<Empty title="No parents available" detail="Enroll the parent account first."/>:parents.data.map(parent=>{
          const id=recordId(parent);return <Pressable key={id} accessibilityRole="radio"
            accessibilityState={{checked:draft.parentId===id}} onPress={()=>patch('parentId',id)} style={{padding:10,margin:3,borderWidth:1,
              borderRadius:9,borderColor:draft.parentId===id?color.primary:color.divider}}>
            <Text style={styles.value}>{draft.parentId===id?'◉':'○'} {String(parent.name??'Parent')} · {String(parent.phone??'')}</Text>
          </Pressable>;
        })}
      </Panel>}
      {step===1&&<Panel><SectionHeading>Clinical intake</SectionHeading>
        <Input label="Diagnosis (comma-separated)" value={draft.diagnosis} onChange={v=>patch('diagnosis',v)}/>
        <Input label="Primary concerns (comma-separated)" value={draft.concerns} onChange={v=>patch('concerns',v)}/>
        <Input label="Therapy targets (comma-separated)" value={draft.targets} onChange={v=>patch('targets',v)}/>
        <Choices label="Support severity" selected={draft.severity} options={['mild','moderate','severe'] as const} onChange={v=>patch('severity',v)}/>
        <Choices label="Birth history" selected={draft.medical.birth_history} options={['normal','premature','complications']} onChange={v=>nested('medical','birth_history',v)}/>
        <Toggle label="Developmental milestones delayed" value={draft.medical.milestones_delay} onChange={v=>nested('medical','milestones_delay',v)}/>
        <Toggle label="Hearing issues" value={draft.medical.hearing_issues} onChange={v=>nested('medical','hearing_issues',v)}/>
        <Toggle label="Vision issues" value={draft.medical.vision_issues} onChange={v=>nested('medical','vision_issues',v)}/>
        <Input label="Current medications (comma-separated)" value={draft.medical.current_medications} onChange={v=>nested('medical','current_medications',v)}/>
      </Panel>}
      {step===2&&<Panel><SectionHeading>History and functional baseline</SectionHeading>
        <Toggle label="Received earlier therapy" value={draft.previous.had_therapy} onChange={v=>nested('previous','had_therapy',v)}/>
        <Input label="Past therapy types (comma-separated)" value={draft.previous.types} onChange={v=>nested('previous','types',v)}/>
        <Input label="Past therapy duration (months)" value={draft.previous.duration_months} keyboardType="numeric" onChange={v=>nested('previous','duration_months',v)}/>
        <Input label="Progress from previous therapy" value={draft.previous.progress_noted} multiline onChange={v=>nested('previous','progress_noted',v)}/>
        <Choices label="Communication" selected={draft.functional.communication_level} options={['non_verbal','single_words','phrases','sentences']} onChange={v=>nested('functional','communication_level',v)}/>
        <Input label="Attention span (minutes)" value={draft.functional.attention_span_mins} keyboardType="numeric" onChange={v=>nested('functional','attention_span_mins',v)}/>
        <Choices label="Social interaction" selected={draft.functional.social_interaction} options={['avoids','parallel','interactive']} onChange={v=>nested('functional','social_interaction',v)}/>
        <Choices label="Motor skills" selected={draft.functional.motor_skills} options={['low','medium','age_appropriate']} onChange={v=>nested('functional','motor_skills',v)}/>
        <Choices label="Behaviour pattern" selected={draft.functional.behavior_pattern} options={['calm','challenging','mixed']} onChange={v=>nested('functional','behavior_pattern',v)}/>
        <SectionHeading>Home environment</SectionHeading>
        <Input label="Primary caregiver" value={draft.home.primary_caregiver} onChange={v=>nested('home','primary_caregiver',v)}/>
        <Input label="Screen time (hours daily)" keyboardType="decimal-pad" value={draft.home.screen_time_hours} onChange={v=>nested('home','screen_time_hours',v)}/>
        <Choices label="Play type" selected={draft.home.play_type} options={['alone','guided','group']} onChange={v=>nested('home','play_type',v)}/>
        <Choices label="Parent involvement" selected={draft.home.parent_involvement} options={['low','medium','high']} onChange={v=>nested('home','parent_involvement',v)}/>
      </Panel>}
      {step===3&&<><SectionHeading>Assigned therapists and routine</SectionHeading>
        {draft.assignments.map((assignment,i)=>{
          const schedule=assignment.schedule[0]??scheduleDefaults();return <Panel key={i}>
            <SectionHeading>Assignment {i+1}</SectionHeading>
            {staff.length?staff.map(user=>{const id=recordId(user);return <Pressable key={id} accessibilityRole="radio"
              accessibilityState={{checked:id===assignment.therapist_id}} onPress={()=>updateAssignment(i,{therapist_id:id})} style={{padding:8,marginVertical:2,
              backgroundColor:id===assignment.therapist_id?colors.primaryPale:colors.background,borderRadius:radius.sm}}>
              <Text style={styles.value}>{id===assignment.therapist_id?'◉':'○'} {String(user.name??'Therapist')} ({String(user.role??'')})</Text>
            </Pressable>}):<Empty title="No therapists available"/>}
            <Choices label="Therapy type" selected={assignment.therapy_type} options={TYPES} onChange={v=>updateAssignment(i,{therapy_type:v})}/>
            <Choices label="Session mode" selected={schedule.enrollment_mode} options={['offline','online'] as const}
              onChange={v=>updateSchedule(i,{enrollment_mode:v})}/>
            <Text style={styles.fieldLabel}>Days of the week</Text><View style={{flexDirection:'row',flexWrap:'wrap',marginBottom:10}}>
              {DAYS.map((day,n)=><Pressable key={day} accessibilityRole="checkbox" accessibilityState={{checked:schedule.days.includes(n)}}
                onPress={()=>updateSchedule(i,{days:schedule.days.includes(n)?schedule.days.filter(x=>x!==n):[...schedule.days,n].sort()})}
                style={{padding:9,margin:3,borderRadius:radius.sm,backgroundColor:schedule.days.includes(n)?colors.primary:colors.primaryPale}}>
                <Text style={{color:schedule.days.includes(n)?colors.textInverse:colors.primary}}>{day}</Text></Pressable>)}
            </View>
            <Input label="From (HH:mm)" value={schedule.from_time} onChange={v=>updateSchedule(i,{from_time:v})}/>
            <Input label="To (HH:mm)" value={schedule.to_time} onChange={v=>updateSchedule(i,{to_time:v})}/>
            <Action danger compact label="Remove assignment" onPress={()=>patch('assignments',draft.assignments.filter((_,j)=>i!==j))}/>
          </Panel>;
        })}
        <Action secondary label="Add therapist assignment" disabled={draft.assignments.length>=30} onPress={()=>patch('assignments',[
          ...draft.assignments,{therapist_id:recordId(staff[0]),therapy_type:'speech',schedule:[scheduleDefaults()]}])}/>
        <Text style={styles.small}>Every therapist/therapy pair must be unique. Schedules may create appointments after save.</Text>
      </>}
      {step===4&&<Panel><SectionHeading>Goals and informed consent</SectionHeading>
        <Input label="Goals priorities (comma-separated)" value={draft.goals.priorities} onChange={v=>nested('goals','priorities',v)}/>
        <Input label="Goals timeline (months)" value={draft.goals.timeline_months} keyboardType="numeric" onChange={v=>nested('goals','timeline_months',v)}/>
        {editId?<Tag tone="amber">Existing guardian consent is preserved. Changes to consent require a separately verified process.</Tag>:<>
          <Input label="Name of guardian who gave informed consent" value={draft.guardianName} onChange={v=>patch('guardianName',v)}/>
          <Toggle label="I verified informed consent from the named guardian" value={draft.guardianConfirmed} onChange={v=>patch('guardianConfirmed',v)}/>
          <Toggle label="The guardian separately consented to external AI processing" value={draft.allowExternalAI} onChange={v=>patch('allowExternalAI',v)}/>
          <Text style={styles.small}>Do not enable external AI consent without explicit informed authorization from the guardian.</Text>
        </>}
      </Panel>}
      {step===5&&<Panel><SectionHeading>Review before writing clinical data</SectionHeading>
        <Text style={styles.value}>Child: {draft.name}</Text><Text style={styles.value}>DOB: {draft.dob} · {draft.gender}</Text>
        <Text style={styles.value}>Parent: {String(parents.data?.find(r=>recordId(r)===draft.parentId)?.name ?? 'Not selected')}</Text>
        <Text style={styles.value}>Diagnosis: {draft.diagnosis}</Text><Text style={styles.value}>Targets: {draft.targets}</Text>
        <Text style={styles.value}>Therapist assignments: {draft.assignments.length}</Text>
        <Text style={styles.value}>Consent: {editId?'Existing consent unchanged':draft.guardianConfirmed?'Recorded':'Missing'}</Text>
        <Text style={[styles.small,{marginTop:12}]}>Please confirm all details and schedules with the family before saving.</Text>
        <Action busy={busy} label={editId?'Save child changes':'Enroll child and schedule sessions'} onPress={()=>setConfirmKind('submit')}/>
      </Panel>}
      <InlineError message={error}/>
      <View style={{flexDirection:'row',gap:12,marginBottom:22}}>
        {step>0?<View style={{flex:1}}><Action secondary label="Previous step" onPress={()=>{setError(null);setStep(i=>i-1);}}/></View>:null}
        {step<STEPS.length-1?<View style={{flex:1}}><Action label="Next step" onPress={goNext}/></View>:null}
      </View>
    </LoadState>

    <ConfirmationDialog
      visible={confirmKind!==null}
      title={confirmKind==='resume'?'Replace unsaved form changes?':confirmKind==='discard'?'Discard private draft?':'Confirm clinical enrollment?'}
      message={confirmKind==='resume'?'Restoring replaces your current unsaved edits with the server draft.':confirmKind==='discard'?'This permanently deletes the stored unfinished form for this account.':'This writes clinical information, binds parent/therapist access, and may schedule sessions. Continue?'}
      confirmLabel={confirmKind==='resume'?'Resume':confirmKind==='discard'?'Discard':'Confirm'}
      destructive={confirmKind==='discard'}
      loading={busy}
      onCancel={()=>{setConfirmKind(null);if(confirmKind==='resume')setPendingRestoredDraft(null);}}
      onConfirm={()=>{
        if(confirmKind==='resume'&&pendingRestoredDraft){
          setDraft(pendingRestoredDraft.draft);setStep(pendingRestoredDraft.step);setDraftError(null);
          setPendingRestoredDraft(null);setConfirmKind(null);
        }else if(confirmKind==='discard'){
          void confirmDiscardDraft();
        }else if(confirmKind==='submit'){
          void submit();
        }
      }}
    />
  </Screen>;
}
