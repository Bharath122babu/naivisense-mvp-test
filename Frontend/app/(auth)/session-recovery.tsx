import React from 'react';
import { Redirect } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { SessionRecovery } from '../../src/components/SessionRecovery';
export default function SessionRecoveryRoute(){
  const {state}=useAuth();
  if(state.status==='authenticated')return <Redirect href="/(app)"/>;
  if(state.status==='unauthenticated')return <Redirect href="/(auth)/login"/>;
  return <SessionRecovery/>;
}
