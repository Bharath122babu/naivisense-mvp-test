import React,{useState} from 'react';
import {Alert,Pressable,Text,View} from 'react-native';
import {useLocalSearchParams,useRouter} from 'expo-router';
import {useAuth} from '../../../src/auth/AuthProvider';
import {api} from '../../../src/api/session';
import {asMessage} from '../../../src/api/client';
import {ASSESSMENT_DOMAINS} from '../../../src/data/assessmentCatalog';
import {buildAssessment,type AssessmentAnswers,type AssessmentType,type AssessmentAnswer} from '../../../src/api/assessmentAuthoring';
import {Action,Heading,InlineError,Input,Panel,Screen,SectionHeading,Tag,styles} from '../../../src/components/Ui';
import {color} from '../../../src/theme/tokens';

const types:AssessmentType[]=['initial','monthly','quarterly'];
const scoreNames=['Not present','Emerging','Partial','Independent'];
function Chips<T extends string|number>({values,chosen,onSelect,label}:{values:readonly T[];chosen:T|undefined;onSelect:(v:T)=>void;label:(v:T)=>string}){
  return <View style={{flexDirection:'row',flexWrap:'wrap',gap:8,marginVertical:10}}>{values.map(v=><Pressable key={String(v)} accessibilityRole="radio" accessibilityState={{checked:chosen===v}}
    onPress={()=>onSelect(v)} style={{borderWidth:1,borderColor:chosen===v?color.primary:color.divider,backgroundColor:chosen===v?color.primaryPale:color.surface,borderRadius:9,paddingHorizontal:12,paddingVertical:11}}>
    <Text style={{color:color.ink,fontWeight:chosen===v?'800':'500'}}>{label(v)}</Text></Pressable>)}</View>;
}
export default function AssessmentNew(){
  const {childId}=useLocalSearchParams<{childId:string}>();const child=typeof childId==='string'?childId:'';
  const {state}=useAuth();const router=useRouter();
  const [formChild]=useState(child),[page,setPage]=useState(0),[type,setType]=useState<AssessmentType>('initial');
  const [answers,setAnswers]=useState<AssessmentAnswers>({});
  const [notes,setNotes]=useState(''),[busy,setBusy]=useState(false),[saved,setSaved]=useState(false),[error,setError]=useState<string|null>(null);
  const [result,setResult]=useState<Record<string,unknown>|null>(null);
  if(state.user?.role!=='therapist')return <Screen><Heading title="Access restricted" description="Only therapists may submit clinical assessments."/></Screen>;
  if(child!==formChild)return <Screen><Heading title="Child changed" description="Reopen the assessment from the correct child record."/></Screen>;
  const domain=ASSESSMENT_DOMAINS[page];
  function change(domainKey:string,key:string,value:AssessmentAnswer|null){
    setAnswers(prev=>{
      const section={...prev[domainKey]};if(value===null)delete section[key];else section[key]=value;
      return {...prev,[domainKey]:section};
    });setError(null);
  }
  function selected(key:string):AssessmentAnswer|undefined{return domain ? answers[domain.key]?.[key] : undefined;}
  async function submit(){
    let payload:ReturnType<typeof buildAssessment>;
    try{payload=buildAssessment(child,type,answers,notes);}catch(e){setError(asMessage(e));return;}
    Alert.alert('Submit clinical assessment?', 'The backend calculates the assessment score and creates a new permanent clinical record. Review measured items before continuing.',[
      {text:'Review again',style:'cancel'},
      {text:'Submit',onPress:()=>void save(payload)},
    ]);
  }
  async function save(payload:ReturnType<typeof buildAssessment>){
    if(busy||saved)return;
    setBusy(true);setError(null);
    try{
      const response=await api.post<Record<string,unknown>>('/assessments',payload);
      setSaved(true);setResult(response);
    }catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  const measured=Object.values(answers).reduce((n,rows)=>n+Object.keys(rows).length,0);
  return <Screen><Heading eyebrow="Therapist only" title="Assessment wizard" description="Based on the 15 original Flutter assessment domains. Unanswered items are not scored."/>
    {saved?<Panel><Tag tone="green">Submitted</Tag><Text style={styles.body}>The backend stored the assessment. Overall score: {String(result?.overall_score_pct??'See report')}.</Text>
      <Action label="Return to child's assessment history" onPress={()=>router.replace({pathname:'/(app)/child/[id]',params:{id:child}})}/></Panel>:
    <><Panel><Text style={styles.rowTitle}>Step {page+1} of {ASSESSMENT_DOMAINS.length+1} · {measured} measured items</Text>
      <Text style={styles.small}>Type: {type}</Text></Panel>
      {page===0&&<><SectionHeading>Assessment type</SectionHeading><Chips values={types} chosen={type} onSelect={setType} label={v=>v}/></>}
      {domain?<><SectionHeading>{domain.title}</SectionHeading>
        {domain.items.map(item=>{
          const answer=selected(item.key);
          return <Panel key={item.key}><Text style={styles.rowTitle}>{item.label}</Text>
            {domain.type==='standard'?<>
              <Chips values={[0,1,2,3]} chosen={'score' in (answer??{})?(answer as {score:number}).score:undefined} onSelect={score=>change(domain.key,item.key,{score})} label={v=>`${v} · ${scoreNames[v]}`}/>
            </>:domain.type==='behavioral'?<>
              <Chips values={['present','absent'] as const} chosen={answer&&'present' in answer?(answer.present?'present':'absent'):undefined}
                onSelect={value=>change(domain.key,item.key,value==='present'?{present:true,intensity:3,frequency:'weekly',triggers:''}:{present:false})} label={v=>v}/>
              {answer&&'present' in answer&&answer.present&&<>
                <Text style={styles.fieldLabel}>Intensity</Text><Chips values={[0,1,2,3,4,5]} chosen={answer.intensity} onSelect={intensity=>change(domain.key,item.key,{...answer,intensity})} label={v=>String(v)}/>
                <Text style={styles.fieldLabel}>Frequency</Text><Chips values={['daily','weekly','monthly'] as const} chosen={answer.frequency as 'daily'|'weekly'|'monthly'} onSelect={frequency=>change(domain.key,item.key,{...answer,frequency})} label={v=>v}/>
                <Input label="Triggers (optional)" value={answer.triggers??''} onChange={triggers=>change(domain.key,item.key,{...answer,triggers})} multiline/>
              </>}
            </>:<>
              <Chips values={['seeking','avoiding','typical'] as const} chosen={answer&&'pattern' in answer?answer.pattern:undefined}
                onSelect={pattern=>change(domain.key,item.key,pattern==='typical'?{pattern}:{pattern,severity:1})} label={v=>v}/>
              {answer&&'pattern' in answer&&answer.pattern!=='typical'&&<><Text style={styles.fieldLabel}>Severity</Text>
                <Chips values={[1,2,3,4,5]} chosen={answer.severity} onSelect={severity=>change(domain.key,item.key,{...answer,severity})} label={v=>String(v)}/></>}
            </>}
            {answer&&<Action label="Clear this measurement" secondary compact onPress={()=>change(domain.key,item.key,null)}/>}
          </Panel>;
        })}</>:
        <><SectionHeading>Review before submission</SectionHeading><Panel><Text style={styles.body}>Measured entries: {measured}. The server will score only completed domains. Unanswered items remain absent, not zero.</Text>
          {ASSESSMENT_DOMAINS.map(d=><Text key={d.key} style={styles.small}>{d.title}: {Object.keys(answers[d.key]??{}).length}/{d.items.length}</Text>)}</Panel>
          <Input label="General clinical notes (optional)" value={notes} onChange={setNotes} multiline/>
          <Action label="Submit measured assessment" busy={busy} disabled={!measured||busy} onPress={()=>void submit()}/></>}
      <InlineError message={error}/>
      <View style={{flexDirection:'row',gap:10}}>
        {page>0&&<View style={{flex:1}}><Action secondary label="Previous" onPress={()=>setPage(p=>p-1)}/></View>}
        {page<ASSESSMENT_DOMAINS.length&&<View style={{flex:1}}><Action label="Next" onPress={()=>setPage(p=>p+1)}/></View>}
      </View>
    </>}
  </Screen>;
}
