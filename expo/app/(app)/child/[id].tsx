import React, { useState } from 'react';
import { Alert, Pressable, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { ApiError, asMessage } from '../../../src/api/client';
import { api } from '../../../src/api/session';
import { data } from '../../../src/data/repositories';
import type { Child, DietPlan, HomePlan, Meal, Session, Task, TaskLog } from '../../../src/data/domain';
import { childAge, prettyDate, recordId } from '../../../src/data/domain';
import { isScheduled, loggedFor, centreDate, planCurrent } from '../../../src/lib/schedule';
import { useRemote } from '../../../src/hooks/useRemote';
import { ActivePlan, SessionCard } from '../../../src/components/DomainCard';
import { DietMealCheckIn } from '../../../src/components/DietMealCheckIn';
import { Action, Empty, Heading, InlineError, Input, Labeled, LoadState, Panel, RecordRow, Screen, SectionHeading, Tag, styles } from '../../../src/components/Ui';
import { color } from '../../../src/theme/tokens';

function optional<T>(load: () => Promise<T>): Promise<T | null> {
  return load().catch((error: unknown) => {
    if (error instanceof ApiError && error.status === 404) return null;
    throw error;
  });
}
function Overview({ child }: { child: Child }) {
  const age = childAge(child);
  const diagnosis = Array.isArray(child.diagnosis) ? child.diagnosis.join(', ') : child.diagnosis;
  return <><SectionHeading>Child information</SectionHeading><Panel>
    <Labeled label="Age" value={age === null ? 'Not recorded' : `${age} years`}/>
    <Labeled label="Date of birth" value={child.dob || 'Not recorded'}/>
    <Labeled label="Diagnosis" value={diagnosis || 'Not recorded'}/>
    <Labeled label="Support needs" value={child.severity || 'Not recorded'}/>
    <Labeled label="Last updated" value={prettyDate(child.updated_at)}/>
  </Panel></>;
}
function ChildToday({ id }: { id: string }) {
  const [busyId, setBusyId] = useState(''); const [note, setNote] = useState(''); const [mutationError, setMutationError] = useState<string | null>(null);
  const plan = useRemote(() => optional(() => data.care.homePlan(id)), [id]);
  const logs = useRemote(() => data.care.homework(id), [id]);
  const centreDay = centreDate(new Date(), plan.data?.center_utc_offset_seconds);
  const active = !!plan.data && planCurrent(plan.data);
  const tasks = active ? (plan.data?.tasks ?? []).filter(t => isScheduled(t, centreDay)) : [];
  async function modify(task: Task, done: boolean) {
    const taskId = task.task_id ?? task.id;
    if (!taskId || !plan.data) return;
    setMutationError(null); setBusyId(taskId);
    try {
      if (done) await data.care.undoTask(plan.data._id, taskId);
      else await data.care.completeTask(plan.data._id, taskId, note);
      setNote(''); await logs.reload();
    } catch (error) { setMutationError(asMessage(error)); }
    finally { setBusyId(''); }
  }
  return <><SectionHeading>Home activities today</SectionHeading>
    <LoadState loading={plan.loading || logs.loading} error={plan.error || logs.error} retry={() => void Promise.all([plan.reload(), logs.reload()])}>
      {active && plan.data ? <>
        <Tag tone="green">Active home plan</Tag>
        <Text style={[styles.body, { marginVertical: 12 }]}>{plan.data.title}</Text>
        {tasks.length ? tasks.map((task, index) => {
          const taskId = task.task_id ?? task.id ?? String(index);
          const done = loggedFor(task, logs.data ?? [], centreDay, plan.data?.center_utc_offset_seconds);
          return <Panel key={taskId}>
            <Text style={styles.sectionTitle}>{task.title ?? task.name ?? `Activity ${index + 1}`}</Text>
            <Text style={styles.body}>{task.description || 'Follow your therapist’s instructions.'}</Text>
            <Tag tone={done ? 'green' : 'amber'}>{done ? 'Recorded today' : 'Not recorded'}</Tag>
            <InlineError message={busyId === taskId ? mutationError : null}/>
            <Action label={done ? 'Undo today’s completion' : 'Mark complete'} secondary={done}
              disabled={!task.task_id && !task.id} busy={busyId === taskId} onPress={() => {
                if (done) Alert.alert('Undo completion?', 'Remove this activity log?', [
                  { text: 'Cancel', style: 'cancel' }, { text: 'Undo', onPress: () => void modify(task, true) }]);
                else void modify(task, false);
              }}/>
          </Panel>;
        }) : <Empty title="No activities scheduled today"/>}
        {!!tasks.length && <Input label="Optional completion note" value={note} onChange={setNote} multiline/>}
      </> : <Empty title="No current home plan" detail="Plans are shown only while active according to your centre calendar."/>}
    </LoadState><InlineError message={mutationError}/>
  </>;
}
function ChildPlans({ id, parent }: { id: string; parent: boolean }) {
  const router = useRouter();
  const role = useAuth().state.user?.role;
  const home = useRemote(() => optional(() => data.care.homePlan(id)), [id]);
  const diet = useRemote(() => optional(() => data.care.dietPlan(id)), [id]);
  return <><SectionHeading>Home plan</SectionHeading>
    <LoadState loading={home.loading} error={home.error} retry={() => void home.reload()}>
      {home.data ? <><ActivePlan plan={home.data}/>
        {(home.data.dos ?? []).length > 0 && <Panel><Text style={styles.sectionTitle}>Recommended</Text>{home.data.dos?.map((item,i)=><Text key={i} style={styles.body}>• {item}</Text>)}</Panel>}
        {(home.data.donts ?? []).length > 0 && <Panel><Text style={styles.sectionTitle}>Avoid</Text>{home.data.donts?.map((item,i)=><Text key={i} style={styles.body}>• {item}</Text>)}</Panel>}
      </> : <Empty title="No home plan currently available"/>}
    </LoadState>
    <SectionHeading>Diet plan</SectionHeading>
    {(role==='dietician'||role==='therapist')&&<Action label="Create a new diet plan" secondary onPress={()=>router.push({pathname:'/(app)/diet/new',params:{childId:id}})}/>}
    {(role==='therapist'||role==='center_head')&&<Action label="Request dietician review" secondary onPress={()=>router.push({pathname:'/(app)/diet/requests',params:{childId:id}})}/>}
    <LoadState loading={diet.loading} error={diet.error} retry={() => void diet.reload()}>
      {diet.data ? <Panel><Text style={styles.sectionTitle}>{diet.data.title || 'Diet plan'}</Text>
        <Text style={styles.body}>{diet.data.description || ''}</Text>
        <Tag tone={planCurrent(diet.data) ? 'green' : 'amber'}>{planCurrent(diet.data) ? 'Current' : 'Not currently active'}</Tag>
        {(diet.data.meals ?? []).map((meal: Meal, index) => <View key={meal.meal_id ?? meal.id ?? index}>
          <RecordRow title={meal.name ?? meal.title ?? `Meal ${index + 1}`}
            description={[meal.meal_time ?? meal.time_of_day, meal.description].filter(Boolean).join(' · ')}/>
        </View>)}
      </Panel> : <Empty title="No diet plan currently available"/>}
      {parent && diet.data && <DietMealCheckIn plan={diet.data}/>}
    </LoadState>
  </>;
}
function ChildHistory({ id }: { id: string }) {
  const router = useRouter(); const sessions = useRemote(() => data.sessions.list(id), [id]);
  return <><SectionHeading>Session history</SectionHeading>
    <LoadState loading={sessions.loading} error={sessions.error} retry={() => void sessions.reload()}>
      {sessions.data?.length ? sessions.data.map((session: Session) => <SessionCard key={session._id} session={session} onPress={() =>
        router.push({ pathname: '/(app)/session/[id]', params: { id: session._id } })}/>) : <Empty title="No sessions"/>}
    </LoadState>
  </>;
}
function ClinicalList({ id, type }: { id: string; type: 'goals' | 'assessments' | 'alerts' }) {
  const role = useAuth().state.user?.role;
  const router = useRouter();
  const loader = type === 'goals' ? data.care.goals : type === 'assessments' ? data.care.assessment : data.care.alerts;
  const list = useRemote(() => loader(id), [id, type]);
  const [kind, setKind] = useState('care'); const [severity, setSeverity] = useState('medium');
  const [description, setDescription] = useState(''); const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  async function raise() {
    if (!description.trim()) { setError('Enter a description.'); return; }
    setBusy(true); setError(null);
    try { await data.care.raiseAlert(id, kind.trim() || 'care', severity, description.trim()); setDescription(''); await list.reload(); }
    catch (e) { setError(asMessage(e)); }
    finally { setBusy(false); }
  }
  const canRaise = role === 'parent' || role === 'therapist' || role === 'clinical_psychologist';
  return <><SectionHeading>{type === 'goals' ? 'Therapy goals' : type === 'assessments' ? 'Assessments' : 'Alerts'}</SectionHeading>
    <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
      {list.data?.length ? list.data.map((item,index) => <Panel key={recordId(item) || String(index)}>
        <RecordRow title={String(item.title || item.type || item.category || item.domain || 'Clinical record')}
          description={String(item.description || item.notes || item.status || '')} right={item.status ? String(item.status) : undefined}
          onPress={type==='assessments'&&recordId(item)?()=>router.push({pathname:'/(app)/assessment/[id]',params:{id:recordId(item)}}):undefined}/>
      </Panel>) : <Empty title="No records found"/>}
    </LoadState>
    {type === 'alerts' && canRaise && <Panel><SectionHeading>Raise a concern</SectionHeading>
      <Input label="Alert type" value={kind} onChange={setKind} hint="Short category, e.g. care, behaviour or safety"/>
      <Text style={styles.fieldLabel}>Severity</Text>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', marginBottom: 10 }}>
        {(['low','medium','high','critical'] as const).map(level=><Pressable key={level} onPress={()=>setSeverity(level)}
          accessibilityRole="button" style={{ padding: 9, margin: 3, borderRadius: 10, backgroundColor: severity === level ? color.primaryPale : '#EDF1F5' }}>
          <Text style={{ color: color.ink, textTransform: 'capitalize' }}>{level}</Text></Pressable>)}
      </View>
      <Input label="Description" value={description} onChange={setDescription} multiline/>
      <InlineError message={error}/><Action label="Submit alert to centre" busy={busy} disabled={!description.trim()} onPress={()=>
        Alert.alert('Submit alert?', 'This will notify the clinical team.', [{text:'Cancel',style:'cancel'},{text:'Submit',onPress:()=>void raise()}])}/>
    </Panel>}
  </>;
}
const tabs = ['Overview','Today','Sessions','Plans','Goals','Assessments','Alerts'] as const;
type Tab = typeof tabs[number];
export default function ChildDetail() {
  const params = useLocalSearchParams<{ id: string }>(); const id = String(params.id ?? '');
  const router = useRouter();
  const role = useAuth().state.user?.role;
  const [selected, setSelected] = useState<Tab>('Overview');
  const child = useRemote<Child>(() => data.children.one(id), [id]);
  return <Screen><Heading eyebrow="Child record" title={child.data?.name || 'Child details'} description="Centre-authorised care information."/>
    <LoadState loading={child.loading} error={child.error} retry={() => void child.reload()}>
      {child.data && <><View style={{ flexDirection:'row', flexWrap:'wrap', marginBottom:16 }}>
        {tabs.filter(tab => role === 'parent' || tab !== 'Today').map(tab=><Pressable accessibilityRole="tab" accessibilityState={{ selected: selected === tab }}
          key={tab} onPress={()=>setSelected(tab)} style={{ margin:3, backgroundColor:selected===tab ? color.primary : color.primaryPale,
            borderRadius:9, paddingHorizontal:12, paddingVertical:10 }}>
          <Text style={{ color:selected===tab?'#FFF':color.primary, fontWeight:'700' }}>{tab}</Text>
        </Pressable>)}
      </View>
      {selected === 'Overview' && <><Overview child={child.data}/><Action secondary label="View 30-day progress report" onPress={()=>router.push({pathname:'/(app)/report/[id]',params:{id}})}/>{role==='center_head'&&<Action secondary label="Open centre clinical report" onPress={()=>router.push({pathname:'/(app)/admin-child/[id]',params:{id}})}/>}<Action secondary label="View accessible clinical videos" onPress={()=>router.push({pathname:'/(app)/videos',params:{childId:id}})}/>{role==='center_head'&&<Action secondary label="Edit child intake" onPress={()=>router.push({pathname:'/(app)/child/new',params:{id}})}/>}</>}
      {selected === 'Today' && <ChildToday id={id}/>}
      {selected === 'Sessions' && <ChildHistory id={id}/>}
      {selected === 'Plans' && <ChildPlans id={id} parent={role==='parent'}/>}
      {selected === 'Goals' && <ClinicalList id={id} type="goals"/>}
      {selected === 'Assessments' && <>
        {role==='therapist'&&<Action label="Start clinical assessment" secondary onPress={()=>router.push({pathname:'/(app)/assessment/new',params:{childId:id}})}/>}
        <ClinicalList id={id} type="assessments"/>
      </>}
      {selected === 'Alerts' && <ClinicalList id={id} type="alerts"/>}
      </>}
    </LoadState>
  </Screen>;
}
