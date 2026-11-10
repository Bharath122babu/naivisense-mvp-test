import React from 'react';
import { useRouter, type Href } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { Heading, Panel, RecordRow, Screen, SectionHeading } from '../../src/components/Ui';
import type { Role } from '../../src/data/domain';
const entry: { label: string; description: string; href: Href; roles?: Role[] }[] = [
  { label: 'My profile', description: 'Account information and password', href: '/(app)/profile' },
  { label: 'Notifications', description: 'Centre messages and updates', href: '/(app)/notifications' },
  { label: 'Clinical videos', description: 'Authorised protected recordings', href: '/(app)/videos', roles: ['parent','center_head','therapist','lead_therapist','dietician','clinical_psychologist'] },
  { label: 'Children', description: 'View permitted child records', href: '/(app)/children', roles: ['parent', 'therapist', 'center_head', 'lead_therapist', 'dietician', 'clinical_psychologist'] },
  { label: 'Appointments', description: 'Sessions and calendar', href: '/(app)/sessions', roles: ['parent', 'therapist', 'center_head', 'lead_therapist', 'dietician', 'clinical_psychologist'] },
  { label: 'AI Workspace', description: 'Authorised clinical assistance', href: '/(app)/workspace', roles: ['center_head','therapist','lead_therapist','dietician','clinical_psychologist'] },
  { label: 'Reviews & feedback', description: 'Session experience and follow-ups', href: '/(app)/reviews', roles: ['center_head','therapist','lead_therapist','parent'] },
  { label: 'Centre team', description: 'Staff and enrolment directory', href: '/(app)/team', roles: ['center_head'] },
  { label: 'Manage enrolments', description: 'Search, edit, deactivate and restore all centre records', href: '/(app)/enrollments', roles: ['center_head'] },
  { label: 'Payments', description: 'Invoices and payment status', href: '/(app)/payments', roles: ['parent','center_head'] },
  { label: 'Verifications', description: 'Clinical completion review', href: '/(app)/verification', roles: ['center_head','therapist','lead_therapist'] },
  { label: 'Centre profile', description: 'Centre information', href: '/(app)/centre', roles: ['center_head'] },
  { label: 'Centre applications', description: 'New membership requests', href: '/(app)/join-requests', roles: ['center_head'] },
  { label: 'Platform centres', description: 'Centre approvals', href: '/(app)/centres', roles: ['platform_admin'] },
  { label: 'Diet requests', description: 'Create, assign and work on diet plan requests', href: '/(app)/diet/requests', roles: ['center_head','therapist','lead_therapist','dietician'] },
  { label: 'AI reference jobs', description: 'Queue and review knowledge ingestion', href: '/(app)/reference-jobs', roles: ['center_head'] },
  { label: 'Google Calendar', description: 'Connection status', href: '/(app)/calendar', roles: ['center_head'] },
];
export default function More() {
  const { state } = useAuth(); const router = useRouter();
  return <Screen><Heading title="More" description="Tools and records available to your account."/>
    <SectionHeading>Explore</SectionHeading>
    {entry.filter(row => !row.roles || row.roles.includes(state.user?.role ?? 'parent')).map(row =>
      <Panel key={row.label} style={{ paddingVertical: 4 }}><RecordRow title={row.label} description={row.description} onPress={() => router.push(row.href)}/></Panel>)}
  </Screen>;
}
