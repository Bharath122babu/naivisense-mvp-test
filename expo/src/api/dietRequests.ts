/** Dietician task-queue contracts, verified against FastAPI clinical router. */
export interface RequestDietInput { childId:string; reason:string; notes?:string }
const id=/^[a-f\d]{24}$/;
export function createDietRequestPayload(input:RequestDietInput){
  if(!id.test(input.childId))throw Error('Select an authorised child first.');
  const reason=input.reason.trim();
  if(!reason||reason.length>5000)throw Error('Request reason must have 1–5000 characters.');
  const notes=input.notes?.trim();
  if(notes && notes.length>10000)throw Error('Notes must be 10000 characters or fewer.');
  return {child_id:input.childId,reason,...(notes?{notes}:{})};
}
export function transitionDietRequest(requestId:string, previous:string, next:'accepted'|'in_progress'){
  if(!id.test(requestId))throw Error('Invalid diet request. Reload the queue.');
  if((previous==='requested'&&next==='accepted')||(previous==='accepted'&&next==='in_progress'))
    return {path:`/diet-requests/${requestId}`,body:{status:next}};
  throw Error('The request status changed. Reload it before continuing.');
}
