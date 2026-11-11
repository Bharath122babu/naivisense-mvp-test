import {ASSESSMENT_DOMAINS} from '../data/assessmentCatalog';
export type AssessmentType = 'initial'|'monthly'|'quarterly';
export type AssessmentAnswer = {score:number;remarks?:string} |
  {present:boolean;intensity?:number;frequency?:string;triggers?:string} |
  {pattern:'seeking'|'avoiding'|'typical';severity?:number;remarks?:string};
export type AssessmentAnswers = Record<string, Record<string,AssessmentAnswer>>;
const IDS=/^[a-f\d]{24}$/;
const isObject=(v:unknown):v is Record<string,unknown> => !!v&&typeof v==='object'&&!Array.isArray(v);
/** Refuse unknown fields instead of allowing a malformed assessment silently to influence scoring. */
export function buildAssessment(childId:string,type:AssessmentType,answers:AssessmentAnswers,notes:string){
  if(!IDS.test(childId))throw Error('Invalid child identifier. Reopen the child record.');
  if(!(['initial','monthly','quarterly'] as string[]).includes(type))throw Error('Invalid assessment type.');
  if(notes.length>5000)throw Error('Notes must be 5000 characters or fewer.');
  if(!isObject(answers))throw Error('Invalid assessment answers.');
  const domains:Record<string,Record<string,AssessmentAnswer>>={};
  const permitted=new Set<string>(ASSESSMENT_DOMAINS.map(d=>d.key));
  for(const key of Object.keys(answers))if(!permitted.has(key))throw Error(`Unsupported assessment domain: ${key}`);
  let measured=0;
  for(const domain of ASSESSMENT_DOMAINS){
    const incoming=answers[domain.key];
    if(incoming===undefined)continue;
    if(!isObject(incoming))throw Error(`Invalid ${domain.title} answers.`);
    const keys=new Set<string>(domain.items.map(i=>i.key));
    const clean:Record<string,AssessmentAnswer>={};
    for(const [key,answer] of Object.entries(incoming)){
      if(!keys.has(key)||!isObject(answer))throw Error(`Invalid item in ${domain.title}.`);
      const raw=answer as Record<string,unknown>;
      if(domain.type==='standard'){
        if(!Number.isInteger(raw.score)||Number(raw.score)<0||Number(raw.score)>3)throw Error(`Score in ${domain.title} must be 0–3.`);
        if(raw.remarks!==undefined && (typeof raw.remarks!=='string'||raw.remarks.length>3000))throw Error('Invalid remarks.');
        clean[key]={score:Number(raw.score),...(raw.remarks?{remarks:String(raw.remarks)}:{})};
      }else if(domain.type==='behavioral'){
        if(typeof raw.present!=='boolean')throw Error('Behavioral items need a present/absent decision.');
        if(raw.present){
          if(!Number.isInteger(raw.intensity)||Number(raw.intensity)<0||Number(raw.intensity)>5)throw Error('Behavior intensity must be 0–5.');
          if(!['daily','weekly','monthly'].includes(String(raw.frequency)))throw Error('Invalid behavior frequency.');
          if(raw.triggers!==undefined && (typeof raw.triggers!=='string'||raw.triggers.length>3000))throw Error('Invalid triggers.');
          clean[key]={present:true,intensity:Number(raw.intensity),frequency:String(raw.frequency),triggers:String(raw.triggers??'')};
        }else clean[key]={present:false};
      }else{
        if(!['seeking','avoiding','typical'].includes(String(raw.pattern)))throw Error('Invalid sensory pattern.');
        if(raw.pattern!=='typical'&&(!Number.isInteger(raw.severity)||Number(raw.severity)<0||Number(raw.severity)>5))throw Error('Sensory severity must be 0–5.');
        if(raw.remarks!==undefined && (typeof raw.remarks!=='string'||raw.remarks.length>3000))throw Error('Invalid remarks.');
        clean[key]={pattern:raw.pattern as 'seeking'|'avoiding'|'typical',...(raw.pattern==='typical'?{}:{severity:Number(raw.severity)}),...(raw.remarks?{remarks:String(raw.remarks)}:{})};
      }
      measured++;
    }
    if(Object.keys(clean).length)domains[domain.key]=clean;
  }
  if(!measured)throw Error('Record at least one measured item before submitting an assessment.');
  return {child_id:childId,assessment:{type,domain_data:domains,general_notes:notes.trim(),is_complete:true}};
}
