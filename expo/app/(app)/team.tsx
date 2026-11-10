import React from 'react';
import {useRouter} from 'expo-router';
import {useAuth} from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import { ResourceList } from '../../src/components/ResourceList';
import { Action, Heading, Screen } from '../../src/components/Ui';
export default function Team() {
  const router=useRouter(); const {state}=useAuth();
  return <Screen><Heading title="Clinical team" eyebrow="Centre directory" description="Staff records are scoped by the backend to your centre."/>
    {state.user?.role==='center_head'&&<><Action label="Enroll parent" onPress={()=>router.push({pathname:'/(app)/members/new',params:{role:'parent'}})}/><Action label="Enroll clinical staff" secondary onPress={()=>router.push({pathname:'/(app)/members/new',params:{role:'therapist'}})}/></>}
    <Action label="Manage parents and clinical staff" secondary onPress={()=>router.push('/(app)/members')}/>
    <ResourceList title="Staff" loader={() => data.users.staff().then(rows => rows.map(row => ({ ...row } as Record<string,unknown>)))} titleKeys={['name','role']} descriptionKeys={['role','email','phone']}/>
  </Screen>;
}
