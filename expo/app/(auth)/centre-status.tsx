import React from 'react';
import { useAuth } from '../../src/auth/AuthProvider';
import { Action, Heading, Labeled, Panel, Screen } from '../../src/components/Ui';
export default function CentreStatus() {
  const { state, restore, logout } = useAuth();
  return <Screen><Heading title="Centre access pending" description="Your centre must be active before clinical records can be opened."/>
    <Panel><Labeled label="Current status" value={state.user?.centreStatus ?? 'Unknown'}/>
      <Labeled label="Centre ID" value={state.user?.centreCode ?? 'Not issued'}/>
      <Labeled label="Reason" value={state.user?.centreReason ?? 'Contact the platform administrator.'}/>
      <Action label="Check again" secondary onPress={() => void restore()}/>
      <Action label="Sign out" danger onPress={() => void logout().catch(() => {})}/></Panel>
  </Screen>;
}
