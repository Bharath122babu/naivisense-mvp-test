import React from 'react';
import {Text} from 'react-native';
import {useLocalSearchParams,useRouter} from 'expo-router';
import {api} from '../../../src/api/session';
import {ASSESSMENT_DOMAINS} from '../../../src/data/assessmentCatalog';
import {useRemote} from '../../../src/hooks/useRemote';
import {Action,Empty,Heading,Labeled,LoadState,Panel,RecordRow,Screen,SectionHeading,Tag,styles} from '../../../src/components/Ui';
import {prettyDate} from '../../../src/data/domain';

type Report={_id:string;child_id:string;type?:string;date?:string;overall_score_pct?:number;risk_level?:string;
  domain_scores?:Record<string,number|null>;previous?:{domain_scores?:Record<string,number|null>}|null;
  score_interpretation?:string;has_measurements?:boolean;general_notes?:string};
function percentage(value:unknown):string{
  return typeof value==='number'&&Number.isFinite(value)&&value>=0&&value<=100?`${Math.round(value)}%`:'Not measured';
}
export default function AssessmentDetail(){
  const {id}=useLocalSearchParams<{id:string}>();const router=useRouter();
  const validId=typeof id==='string'&&/^[a-f\d]{24}$/.test(id)?id:'';
  const record=useRemote<Report>(()=>validId?api.get<Report>(`/assessments/${validId}`):Promise.reject(Error('Invalid assessment identifier.')),[validId]);
  return <Screen><Heading eyebrow="Clinical report" title="Assessment result" description="These are measured scores provided by the authorised FastAPI backend—not a clinical diagnosis."/>
    <LoadState loading={record.loading} error={record.error} retry={()=>void record.reload()}>
      {record.data?<><Panel>
        <Labeled label="Type" value={record.data.type??'Assessment'}/>
        <Labeled label="Recorded on" value={prettyDate(record.data.date)}/>
        <Text style={styles.sectionTitle}>Overall measured score: {percentage(record.data.overall_score_pct)}</Text>
        <Tag tone={record.data.risk_level==='green'?'green':record.data.risk_level==='red'?'red':'amber'}>{record.data.risk_level??'Unspecified'}</Tag>
        <Text style={styles.small}>This is a normalized item score, not an independent developmental quotient or diagnosis.</Text>
      </Panel>
      <SectionHeading>Domain breakdown</SectionHeading>
      {ASSESSMENT_DOMAINS.map(domain=>{
        const score=record.data?.domain_scores?.[domain.key];
        const earlier=record.data?.previous?.domain_scores?.[domain.key];
        return <Panel key={domain.key} style={{paddingVertical:4}}><RecordRow title={domain.title}
          description={typeof earlier==='number'?`Previous: ${percentage(earlier)}`:'No previous measure'} right={percentage(score)}/></Panel>;
      })}
      {record.data.general_notes&&<Panel><SectionHeading>Clinical notes</SectionHeading><Text style={styles.body}>{record.data.general_notes}</Text></Panel>}
      <Action label="Return to children" secondary onPress={()=>router.replace('/(app)/children')}/>
      </>:<Empty title="Assessment not available"/>}
    </LoadState>
  </Screen>;
}
