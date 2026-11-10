import React from 'react';
import { useRouter } from 'expo-router';
import { data } from '../../src/data/repositories';
import { useRemote } from '../../src/hooks/useRemote';
import { Action, Empty, Heading, Labeled, LoadState, Panel, Screen, SectionHeading } from '../../src/components/Ui';
export default function Calendar() {
  const router = useRouter(); const status = useRemote(() => data.utility.googleStatus(), []);
  return <Screen><Heading title="Calendar integration" eyebrow="Scheduling" description="Read-only connection status; event changes must remain managed by the authorised backend."/>
    <SectionHeading>Connection</SectionHeading>
    <LoadState loading={status.loading} error={status.error} retry={()=>void status.reload()}>
      {status.data ? <Panel>
        <Labeled label="Connected" value={status.data.connected === true ? 'Yes' : 'No'}/>
        <Labeled label="Sync status" value={String(status.data.state ?? 'Unknown')}/>
      </Panel> : <Empty title="No connection information"/>}
    </LoadState>
    <Action label="View scheduled sessions" secondary onPress={()=>router.push('/(app)/sessions')}/>
  </Screen>;
}
