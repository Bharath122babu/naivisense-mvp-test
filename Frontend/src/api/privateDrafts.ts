/** Private server-encrypted drafts; never persist clinical form data in AsyncStorage. */
export interface DraftEnvelope { content: Record<string,unknown>|null; updated_at?:string }
export function childDraftKey(editId?:string):string{
  if (!editId) return 'child-enrollment:new';
  if (!/^[a-f\d]{24}$/.test(editId))throw new Error('Invalid child draft scope.');
  return `child-enrollment:${editId}`;
}
export function privateDraftPath(key:string):string{
  if (!/^(?:child-enrollment:(?:new|[a-f\d]{24})|staff-enrollment:(?:new|[a-f\d]{24})|assessment:[a-f\d]{24}:(?:initial|monthly|quarterly))$/.test(key)){
    throw new Error('Unsupported private draft scope.');
  }
  return `/form-drafts/${key}`;
}
export function parseDraftEnvelope(v:unknown):DraftEnvelope{
  if (!v||typeof v!=='object'||Array.isArray(v))throw new Error('Invalid draft response.');
  const data=v as Record<string,unknown>;
  const content=data.content;
  if (content!==null&&(typeof content!=='object'||Array.isArray(content)||!content))throw new Error('Invalid draft content.');
  if (data.updated_at!==undefined && (typeof data.updated_at!=='string'||!Number.isFinite(Date.parse(data.updated_at)))){
    throw new Error('Invalid draft revision timestamp.');
  }
  return {content:content as Record<string,unknown>|null, updated_at:data.updated_at as string|undefined};
}

import {defaultChildDraft, type ChildEnrollmentDraft} from './childEnrollment';
/** Restore incomplete clinical drafts without trusting unvalidated server JSON. */
export function parseSavedChildDraft(content:Record<string,unknown>):{step:number;draft:ChildEnrollmentDraft}{
  if (content.version!==1||!Number.isInteger(content.step)||(content.step as number)<0||(content.step as number)>5 ||
      !content.draft||typeof content.draft!=='object'||Array.isArray(content.draft))throw new Error('Unsupported child draft version.');
  const raw=content.draft as Record<string,unknown>;
  const initial=defaultChildDraft() as unknown as Record<string,unknown>;
  const safe:Record<string,unknown>={};
  function copyScalarShape(seed:Record<string,unknown>,obj:Record<string,unknown>,label:string):Record<string,unknown>{
    const out:Record<string,unknown>={};
    for(const [key,value] of Object.entries(seed)){
      const supplied=obj[key];
      if(typeof value==='string'&&typeof supplied==='string'&&supplied.length<=10000)out[key]=supplied;
      else if(typeof value==='boolean'&&typeof supplied==='boolean')out[key]=supplied;
      else if(value&&typeof value==='object'&&!Array.isArray(value)&&supplied&&typeof supplied==='object'&&!Array.isArray(supplied)){
        out[key]=copyScalarShape(value as Record<string,unknown>,supplied as Record<string,unknown>,`${label}.${key}`);
      }else throw new Error(`Invalid saved field ${label}.${key}.`);
    }
    return out;
  }
  for(const [key,value] of Object.entries(initial)){
    if(key==='assignments')continue;
    const piece=copyScalarShape({[key]:value},raw,'draft');
    safe[key]=piece[key];
  }
  if(!Array.isArray(raw.assignments)||raw.assignments.length>30)throw new Error('Invalid saved therapist assignments.');
  safe.assignments=raw.assignments.map(entry=>{
    if(!entry||typeof entry!=='object'||Array.isArray(entry))throw new Error('Invalid saved assignment.');
    const a=entry as Record<string,unknown>;
    if(typeof a.therapist_id!=='string'||typeof a.therapy_type!=='string'||
      !Array.isArray(a.schedule)||a.schedule.length>30)throw new Error('Invalid saved therapist schedule.');
    return {therapist_id:a.therapist_id,therapy_type:a.therapy_type,
      schedule:a.schedule.map(s=>{
        if(!s||typeof s!=='object'||Array.isArray(s))throw new Error('Invalid draft schedule.');
        const schedule=s as Record<string,unknown>;
        if(typeof schedule.enrollment_mode!=='string'||typeof schedule.from_time!=='string'||
          typeof schedule.to_time!=='string'||!Array.isArray(schedule.days)||
          schedule.days.length>7||schedule.days.some(d=>!Number.isInteger(d)||d<0||d>6)){
          throw new Error('Invalid saved weekly schedule.');
        }
        return {enrollment_mode:schedule.enrollment_mode,from_time:schedule.from_time,
          to_time:schedule.to_time,days:[...schedule.days]};
      })};
  });
  return {step:content.step as number,draft:safe as unknown as ChildEnrollmentDraft};
}
