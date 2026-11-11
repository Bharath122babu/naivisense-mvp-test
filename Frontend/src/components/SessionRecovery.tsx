import React from 'react';
import { ActivityIndicator, Text, View } from 'react-native';
import { useAuth } from '../auth/AuthProvider';
import { recoveryView } from '../auth/recoveryPolicy';
import { Action, InlineError } from './Ui';
import { color } from '../theme/tokens';

export function SessionRecovery() {
  const {state, restore, retryLogout, logout}=useAuth();
  const view=recoveryView(state.status);
  const pending=state.status==='signOutPending';
  const doAction=()=>view.primary==='signout'?retryLogout():restore();
  return <View style={{flex:1,justifyContent:'center',padding:28,backgroundColor:color.bg}}>
    <Text accessibilityRole="header" style={{fontSize:25,color:color.ink,fontWeight:'800',marginBottom:14}}>
      {view.title}
    </Text>
    <Text accessibilityLiveRegion="polite" style={{color:color.muted,lineHeight:22,marginBottom:14}}>
      {view.description}
    </Text>
    <InlineError message={state.error}/>
    {state.busy||state.status==='boot'?<ActivityIndicator accessibilityLabel="Checking session" color={color.primary}/>:
      view.primary&&view.primaryLabel?<Action label={view.primaryLabel} busy={state.busy}
        onPress={()=>void doAction().catch(()=>{/* AuthProvider displays server outcome. */})}/>:null}
    {view.allowSignout&&!state.busy?<Action secondary label="Sign out securely"
      onPress={()=>void logout().catch(()=>{/* Pending sign-out locks accounts until confirmed. */})}/>:null}
    {pending?<Text style={{color:color.muted,fontSize:12,marginTop:15}}>
      The device does not unlock account data until sign-out is confirmed or the server explicitly revokes the session.
    </Text>:null}
  </View>;
}
