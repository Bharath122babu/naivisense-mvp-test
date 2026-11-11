/** Stateless recovery copy/action mapping; no account name, ID or clinical data. */
export type RecoveryStatus = 'boot'|'authenticated'|'unauthenticated'|'unavailable'|'signOutPending';
export interface RecoveryView {
 title:string; description:string; primary:'retry'|'signout'|null; primaryLabel:string|null; allowSignout:boolean;
}
export function recoveryView(status:RecoveryStatus):RecoveryView {
 switch(status){
  case 'signOutPending':return {title:'Account screens locked',
    description:'Finish signing out on the server before using this app again.',
    primary:'signout',primaryLabel:'Retry sign-out',allowSignout:false};
  case 'unavailable':return {title:'Checking your session',
    description:'Your saved session has not been verified. No account data is shown.',
    primary:'retry',primaryLabel:'Retry session check',allowSignout:true};
  case 'boot':return {title:'Checking your session',
    description:'Verifying your saved session with the server.',
    primary:null,primaryLabel:null,allowSignout:false};
  default:return {title:'Session recovery',
    description:'Session recovery is not required.',
    primary:null,primaryLabel:null,allowSignout:false};
 }
}
