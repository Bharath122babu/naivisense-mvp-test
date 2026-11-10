import React, {useEffect, useState} from 'react';
import {Alert, Pressable, Text, View} from 'react-native';
import {useLocalSearchParams, useRouter} from 'expo-router';
import {useAuth} from '../../../src/auth/AuthProvider';
import {api} from '../../../src/api/session';
import {asMessage} from '../../../src/api/client';
import {buildMemberPayload, isUsableInvite, memberCreatePath,
  type AvailabilitySlot, type MemberRole, type StaffFields} from '../../../src/api/memberEnrollment';
import {Action, Empty, Heading, InlineError, Input, LoadState, Panel, Screen, SectionHeading, Tag, styles} from '../../../src/components/Ui';
import {useRemote} from '../../../src/hooks/useRemote';
import {color} from '../../../src/theme/tokens';

const roles:MemberRole[]=['parent','therapist','lead_therapist','dietician','clinical_psychologist'];
const DAY=['Sun','Mon','Tue','Wed','Thu','Fri','Sat'];
const initialStaff:StaffFields={qualification:'',yearsExperience:'0',licenseNumber:'',certifications:'',conditions:'',
  methods:'',ageGroups:'',workplaceType:'clinic',organizationName:'',duration:'45',
  slots:[{day:1,from_time:'09:00',to_time:'17:00',mode:'offline'}]};
function selectText(list:unknown):string{return Array.isArray(list)?list.map(String).join(', '):'';}
function staffFromServer(p:Record<string,unknown>):StaffFields{
  const raw = Array.isArray(p.booking_availability) ? p.booking_availability : p.available_slots;
  const slots=Array.isArray(raw)?raw.filter(item=>item&&typeof item==='object').map(item=>{
    const s=item as Record<string,unknown>;
    return {day:Number(s.day),from_time:String(s.from_time??'09:00'),to_time:String(s.to_time??'17:00'),mode:s.mode==='online'?'online':'offline'} as AvailabilitySlot;
  }):[];
  return {qualification:String(p.qualification??''),yearsExperience:String(p.years_experience??'0'),
    licenseNumber:String(p.license_number??''),certifications:selectText(p.certifications),conditions:selectText(p.conditions_handled),
    methods:selectText(p.therapy_methods),ageGroups:selectText(p.age_groups),workplaceType:String(p.workplace_type??'clinic'),
    organizationName:String(p.organization_name??''),duration:String(p.session_duration??45),slots:slots.length?slots:initialStaff.slots};
}
export default function MemberEnrollment(){
  const params=useLocalSearchParams<{id?:string;role?:string}>();
  const editId=typeof params.id==='string'?params.id:'';
  const selectedRole:MemberRole=roles.includes(params.role as MemberRole)?params.role as MemberRole:'parent';
  const router=useRouter(); const {state}=useAuth();
  const [role,setRole]=useState<MemberRole>(selectedRole);
  const [name,setName]=useState(''); const [phone,setPhone]=useState(''); const [email,setEmail]=useState('');
  const [staff,setStaff]=useState<StaffFields>(initialStaff);
  const [busy,setBusy]=useState(false);const [error,setError]=useState<string|null>(null);
  const [invitation,setInvitation]=useState<string|null>(null);const [complete,setComplete]=useState(false);
  const user=useRemote<Record<string,unknown>|null>(()=>editId?api.get(`/users/${encodeURIComponent(editId)}`):Promise.resolve(null),[editId]);
  useEffect(()=>{
    if (!editId||!user.data) return;
    const current=user.data;
    setName(String(current.name??''));setPhone(String(current.phone??''));setEmail(String(current.email??''));
    if(roles.includes(current.role as MemberRole))setRole(current.role as MemberRole);
    setStaff(staffFromServer(current.profile&&typeof current.profile==='object'?current.profile as Record<string,unknown>:{}));
  },[editId,user.data]);
  const allowed=state.user?.role==='center_head';
  const patchStaff=(key:keyof StaffFields,value:string)=>setStaff(s=>({...s,[key]:value}));
  const patchSlot=(i:number,changes:Partial<AvailabilitySlot>)=>setStaff(s=>({...s,slots:s.slots.map((slot,n)=>n===i?{...slot,...changes}:slot)}));
  async function submit(){
    if(busy||complete)return;
    setBusy(true);setError(null);
    try{
      const payload=buildMemberPayload({role,name,phone,email,staff:role==='parent'?undefined:staff});
      if(editId){
        // Role cannot be changed by PATCH: backend controls user.role.
        delete payload.role;
        await api.patch(`/users/${encodeURIComponent(editId)}`,payload);
        setComplete(true);
        Alert.alert('Member updated','The centre record was updated.');
      }else{
        const response=await api.post<Record<string,unknown>>(memberCreatePath(role),payload);
        const link=response.invite_url;
        setInvitation(isUsableInvite(link)?link:null);
        setComplete(true);
        if(!isUsableInvite(link))setError('Member created but no safe invitation URL was returned. Use Resend invitation from member management.');
      }
    }catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  function confirm(){Alert.alert(editId?'Update member?':'Enroll member?',
    editId?'Review the details before changing this member.':'A new private invitation will be issued. Verify the recipient identity before sharing it.',[
      {text:'Cancel',style:'cancel'},{text:editId?'Save':'Enroll',onPress:()=>void submit()},
    ]);}
  if(!allowed)return <Screen><Heading title="Enrol members"/><Empty title="Centre head authorization required"/></Screen>;
  if(complete)return <Screen><Heading title={editId?'Member updated':'Member enrolled'}/>
    <Panel><Tag tone="green">{editId?'Saved':'Created'}</Tag>
      <Text style={styles.body}>A created member must activate their account using the private invitation before signing in.</Text>
      {!!invitation&&<><SectionHeading>One-time private invitation</SectionHeading>
        <Text style={styles.body}>Only disclose this link to the verified recipient through an approved private channel. Treat it as a secret. It is not stored in the form.</Text>
        <Text selectable style={[styles.value,{marginTop:10,marginBottom:16}]}>{invitation}</Text></>}
      <InlineError message={error}/><Action label="Return to team" onPress={()=>{setInvitation(null);router.replace('/(app)/team');}}/></Panel>
    </Screen>;
  return <Screen><Heading title={editId?'Edit member':'Enroll member'} eyebrow="Centre administration"
    description="Original Flutter enrolment workflow, using the FastAPI member contracts. Document uploads are not migrated yet."/>
    {editId?<LoadState loading={user.loading} error={user.error} retry={()=>void user.reload()}>
      <Tag tone="amber">Editing existing account</Tag></LoadState>:null}
    {!editId&&<><SectionHeading>Account role</SectionHeading><View style={{flexDirection:'row',flexWrap:'wrap',marginBottom:15}}>
      {roles.map(item=><Pressable accessibilityRole="radio" accessibilityState={{checked:role===item}}
        key={item} onPress={()=>setRole(item)} style={{padding:10,margin:3,borderRadius:8,backgroundColor:role===item?color.primary:color.primaryPale}}>
        <Text style={{color:role===item?'#FFF':color.primary}}>{item.replace(/_/g,' ')}</Text></Pressable>)}
    </View></>}
    <Panel><SectionHeading>Contact details</SectionHeading>
      <Input label="Full name" value={name} onChange={setName}/>
      <Input label="Phone (international format)" value={phone} onChange={setPhone} keyboardType="phone-pad" hint="E.g. +919876543210; an Indian 10-digit mobile number is also accepted."/>
      <Input label="Email (optional)" value={email} onChange={setEmail} keyboardType="email-address" autoCapitalize="none"/>
    </Panel>
    {role!=='parent'&&<Panel><SectionHeading>Professional details</SectionHeading>
      <Input label="Qualification" value={staff.qualification} onChange={v=>patchStaff('qualification',v)}/>
      <Input label="Years of experience" value={staff.yearsExperience} onChange={v=>patchStaff('yearsExperience',v)} keyboardType="numeric"/>
      <Input label="License number (optional)" value={staff.licenseNumber} onChange={v=>patchStaff('licenseNumber',v)}/>
      <Input label="Certifications (comma-separated)" value={staff.certifications} onChange={v=>patchStaff('certifications',v)}/>
      <Input label="Conditions handled (comma-separated)" value={staff.conditions} onChange={v=>patchStaff('conditions',v)}/>
      <Input label="Methods (comma-separated)" value={staff.methods} onChange={v=>patchStaff('methods',v)}/>
      <Input label="Age groups (comma-separated)" value={staff.ageGroups} onChange={v=>patchStaff('ageGroups',v)}/>
      <Input label="Workplace type" value={staff.workplaceType} onChange={v=>patchStaff('workplaceType',v)}/>
      <Input label="Organisation (optional)" value={staff.organizationName} onChange={v=>patchStaff('organizationName',v)}/>
      <Input label="Session duration (minutes)" value={staff.duration} onChange={v=>patchStaff('duration',v)} keyboardType="numeric"/>
      <SectionHeading>Bookable weekly availability</SectionHeading>
      {staff.slots.map((slot,i)=><Panel key={i}>
        <Text style={styles.fieldLabel}>Day</Text><View style={{flexDirection:'row',flexWrap:'wrap'}}>{DAY.map((day,d)=><Pressable key={day}
          accessibilityRole="radio" accessibilityState={{checked:slot.day===d}} onPress={()=>patchSlot(i,{day:d})}
          style={{margin:2,padding:7,borderRadius:8,backgroundColor:slot.day===d?color.primary:color.primaryPale}}>
          <Text style={{color:slot.day===d?'#FFF':color.primary}}>{day}</Text></Pressable>)}</View>
        <Input label="From (HH:mm)" value={slot.from_time} onChange={v=>patchSlot(i,{from_time:v})}/>
        <Input label="To (HH:mm)" value={slot.to_time} onChange={v=>patchSlot(i,{to_time:v})}/>
        <View style={{flexDirection:'row',gap:8}}>{(['offline','online'] as const).map(mode=><Pressable key={mode}
          accessibilityRole="radio" accessibilityState={{checked:slot.mode===mode}}
          onPress={()=>patchSlot(i,{mode})} style={{padding:9,backgroundColor:slot.mode===mode?color.primary:color.primaryPale,borderRadius:8}}>
          <Text style={{color:slot.mode===mode?'#FFF':color.primary}}>{mode}</Text></Pressable>)}</View>
        <Action label="Remove slot" danger compact disabled={staff.slots.length===1}
          onPress={()=>setStaff(s=>({...s,slots:s.slots.filter((_,j)=>i!==j)}))}/>
      </Panel>)}
      <Action label="Add availability slot" secondary disabled={staff.slots.length>=50}
        onPress={()=>setStaff(s=>({...s,slots:[...s.slots,{day:1,from_time:'09:00',to_time:'17:00',mode:'offline'}]}))}/>
    </Panel>}
    <InlineError message={error}/>
    <Action label={editId?'Save changes':'Enroll and issue invitation'} busy={busy} disabled={!!editId&&(!user.data||user.loading||!!user.error)} onPress={confirm}/>
  </Screen>;
}
