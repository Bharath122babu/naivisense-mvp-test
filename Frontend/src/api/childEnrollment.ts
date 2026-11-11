/**
 * Contract adapter for the original Flutter ChildEnrollmentWizardScreen.
 * Produces strictly typed payloads for FastAPI ChildCreate/ChildWrite.
 * Source: naivisense/lib/features/center_head/screens/enrollment_wizard_screen.dart.
 */
export type ChildGender='boy'|'girl'|'other';
export type ChildSeverity='mild'|'moderate'|'severe';
export type TherapyType='speech'|'ot'|'behavior'|'special_ed'|'physical'|'social_skills'|'sensory_integration'|'aba';
export type ScheduleMode='online'|'offline';
export interface ChildSchedule {enrollment_mode:ScheduleMode;days:number[];from_time:string;to_time:string}
export interface ChildAssignment {therapist_id:string;therapy_type:TherapyType;schedule:ChildSchedule[]}
export interface ChildEnrollmentDraft {
  name:string;nickname:string;dob:string;gender:ChildGender;severity:ChildSeverity;
  parentId:string;diagnosis:string;targets:string;concerns:string;
  assignments:ChildAssignment[];
  medical:{birth_history:string;milestones_delay:boolean;hearing_issues:boolean;vision_issues:boolean;current_medications:string};
  previous:{had_therapy:boolean;types:string;duration_months:string;progress_noted:string};
  functional:{communication_level:string;attention_span_mins:string;social_interaction:string;motor_skills:string;behavior_pattern:string};
  home:{primary_caregiver:string;screen_time_hours:string;play_type:string;parent_involvement:string};
  goals:{priorities:string;timeline_months:string};
  guardianName:string;guardianConfirmed:boolean;allowExternalAI:boolean;
}
const ID=/^[a-f\d]{24}$/;
const HHMM=/^(?:[01]\d|2[0-3]):[0-5]\d$/;
const THERAPIES:TherapyType[]=['speech','ot','behavior','special_ed','physical','social_skills','sensory_integration','aba'];
const EPOCH_DAY=86400000;
const list=(text:string,label:string,required=false):string[]=>{
  const a=[...new Set(text.split(',').map(s=>s.trim()).filter(Boolean))];
  if(a.length>30||a.some(s=>s.length>1000)||(required&&!a.length))throw new Error(`Provide ${label} (maximum 30 items).`);
  return a;
};
const enumValue=(value:string,allowed:readonly string[],field:string):string=>{
  if(!allowed.includes(value))throw new Error(`${field} has an invalid value.`);return value;
};
const bounded=(value:string,label:string,lo:number,hi:number):number=>{
  if(!/^\d+(?:\.\d+)?$/.test(value.trim()))throw new Error(`${label} must be numeric.`);
  const n=Number(value);if(!Number.isFinite(n)||n<lo||n>hi)throw new Error(`${label} must be ${lo}–${hi}.`);
  return n;
};
const integer=(value:string,label:string,lo:number,hi:number):number=>{
  const n=bounded(value,label,lo,hi);if(!Number.isSafeInteger(n))throw new Error(`${label} must be a whole number.`);return n;
};
export function validateChildDate(value:string,now=new Date()):string{
  if(!/^\d{4}-\d\d-\d\d$/.test(value))throw new Error('Date of birth must be YYYY-MM-DD.');
  const parts = value.split('-').map(Number);
  const year = parts[0] ?? 0;
  const month = parts[1] ?? 0;
  const day = parts[2] ?? 0;
  const millis=Date.UTC(year,month-1,day);
  const parsed=new Date(millis);
  if(parsed.getUTCFullYear()!==year||parsed.getUTCMonth()!==month-1||parsed.getUTCDate()!==day||
    millis>now.getTime()||millis<0||!Number.isFinite(millis)) throw new Error('Enter a valid, non-future date of birth.');
  return value;
}
export function validateAssignments(assignments:ChildAssignment[]):ChildAssignment[]{
  if(!assignments.length||assignments.length>30)throw new Error('Select at least one therapist and therapy type.');
  const keys=new Set<string>();
  return assignments.map(a=>{
    if(!ID.test(a.therapist_id)||!THERAPIES.includes(a.therapy_type))throw new Error('Invalid therapist or therapy assignment.');
    const key=`${a.therapist_id}:${a.therapy_type}`;
    if(keys.has(key))throw new Error('Duplicate therapist and therapy type.');keys.add(key);
    if(!Array.isArray(a.schedule)||!a.schedule.length||a.schedule.length>30)throw new Error('Every assignment requires a schedule.');
    return {therapist_id:a.therapist_id,therapy_type:a.therapy_type,schedule:a.schedule.map(s=>{
      if(!['online','offline'].includes(s.enrollment_mode)||!Array.isArray(s.days)||!s.days.length||
        s.days.length>7||s.days.some(d=>!Number.isInteger(d)||d<0||d>6)||new Set(s.days).size!==s.days.length||
        !HHMM.test(s.from_time)||!HHMM.test(s.to_time)||s.from_time>=s.to_time){
        throw new Error('Schedule must have valid days, mode, and a start time before end time.');
      }
      return {enrollment_mode:s.enrollment_mode,days:[...s.days],from_time:s.from_time,to_time:s.to_time};
    })};
  });
}
export function buildChildEnrollment(d:ChildEnrollmentDraft,{editing=false,expectedVersion,now=new Date()}:
  {editing?:boolean;expectedVersion?:string;now?:Date}={}):Record<string,unknown>{
  const name=d.name.trim();
  if(!name||name.length>100)throw new Error('Child name must be 1–100 characters.');
  if(d.nickname.trim().length>120)throw new Error('Nickname must be no more than 120 characters.');
  if(!ID.test(d.parentId))throw new Error('Select a parent from your centre.');
  const assignments=validateAssignments(d.assignments);
  const result:Record<string,unknown>={
    name,nickname:d.nickname.trim()||null,dob:validateChildDate(d.dob,now),
    gender:enumValue(d.gender,['boy','girl','other'],'Gender'),
    severity:enumValue(d.severity,['mild','moderate','severe'],'Support severity'),
    parent_id:d.parentId,therapists:assignments,
    diagnosis:list(d.diagnosis,'diagnosis',true),primary_concerns:list(d.concerns,'primary concerns'),
    therapy_targets:list(d.targets,'therapy targets',true),
    medical:{birth_history:enumValue(d.medical.birth_history,['normal','premature','complications'],'Birth history'),
      milestones_delay:d.medical.milestones_delay,hearing_issues:d.medical.hearing_issues,vision_issues:d.medical.vision_issues,
      current_medications:list(d.medical.current_medications,'medications')},
    previous_therapy:{had_therapy:d.previous.had_therapy,types:list(d.previous.types,'past therapies'),
      duration_months:integer(d.previous.duration_months,'Prior therapy duration',0,1000),progress_noted:d.previous.progress_noted.trim()},
    functional_baseline:{communication_level:enumValue(d.functional.communication_level,
      ['non_verbal','single_words','phrases','sentences'],'Communication level'),
      attention_span_mins:integer(d.functional.attention_span_mins,'Attention span',0,120),
      social_interaction:enumValue(d.functional.social_interaction,['avoids','parallel','interactive'],'Social interaction'),
      motor_skills:enumValue(d.functional.motor_skills,['low','medium','age_appropriate'],'Motor skills'),
      behavior_pattern:enumValue(d.functional.behavior_pattern,['calm','challenging','mixed'],'Behaviour pattern')},
    home_context:{primary_caregiver:d.home.primary_caregiver.trim(),screen_time_hours:bounded(d.home.screen_time_hours,'Screen time',0,24),
      play_type:enumValue(d.home.play_type,['alone','guided','group'],'Play type'),
      parent_involvement:enumValue(d.home.parent_involvement,['low','medium','high'],'Parent involvement')},
    goals:{priorities:list(d.goals.priorities,'goal priorities'),timeline_months:integer(d.goals.timeline_months,'Goal timeline',0,240)},
  };
  if(editing){
    // Production edit-version checks reject blind overwrites (428).
    if(!expectedVersion||Number.isNaN(Date.parse(expectedVersion)))throw new Error('Reload this child to obtain a valid revision before editing.');
    result.expected_edit_version=expectedVersion;
    // Editing existing clinical data does not silently overwrite guardian consent.
  }else{
    if(!d.guardianConfirmed||!d.guardianName.trim())throw new Error('Record informed guardian consent before creating the child.');
    if(!Number.isFinite(now.getTime()))throw new Error('Current time is unavailable.');
    result.consent_record={confirmed:true,given_by:d.guardianName.trim(),given_at:now.toISOString(),allow_external_ai:d.allowExternalAI};
  }
  return result;
}
export function defaultChildDraft():ChildEnrollmentDraft{return {
  name:'',nickname:'',dob:'',gender:'boy',severity:'mild',parentId:'',diagnosis:'',targets:'',concerns:'',assignments:[],
  medical:{birth_history:'normal',milestones_delay:false,hearing_issues:false,vision_issues:false,current_medications:''},
  previous:{had_therapy:false,types:'',duration_months:'0',progress_noted:''},
  functional:{communication_level:'non_verbal',attention_span_mins:'0',social_interaction:'avoids',motor_skills:'low',behavior_pattern:'calm'},
  home:{primary_caregiver:'',screen_time_hours:'0',play_type:'guided',parent_involvement:'medium'},
  goals:{priorities:'',timeline_months:'6'},guardianName:'',guardianConfirmed:false,allowExternalAI:false,
};}
