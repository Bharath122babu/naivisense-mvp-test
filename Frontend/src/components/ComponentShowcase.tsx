import React, { useState } from 'react';
import { View } from 'react-native';
import { layout, space } from '../theme/tokens';
import {
  Avatar,
  BottomSheet,
  Button,
  Card,
  ConfirmationDialog,
  DateField,
  Divider,
  EmptyState,
  ErrorState,
  FormField,
  IconButton,
  LoadingIndicator,
  NoticeBanner,
  PageHeader,
  ProgressIndicator,
  Screen,
  SearchField,
  SectionHeader,
  SelectField,
  SkeletonPlaceholder,
  StatusBadge,
  Surface,
  Tag,
  UserIdentity,
  type ClinicalStatus,
  type SelectOption,
} from './Ui';

const DISCIPLINE_OPTIONS: SelectOption<string>[] = [
  { label: 'Occupational Therapy', value: 'ot', description: 'Sensory integration & fine motor skills' },
  { label: 'Speech & Language', value: 'slp', description: 'Expressive & pragmatic communication' },
  { label: 'Applied Behavior', value: 'aba', description: 'Behavioral regulation & daily routines' },
  { label: 'Pediatric Nutrition', value: 'diet', description: 'Structured clinical dietary plans' },
  { label: 'Clinical Psychology', value: 'psych', description: 'Developmental diagnostic assessments' },
];

const STATUS_SHOWCASE: ClinicalStatus[] = [
  'active',
  'approved',
  'completed',
  'in_progress',
  'pending',
  'warning',
  'rejected',
  'error',
  'inactive',
];

/**
 * Development-only visual preview matrix for Step 02 reusable UI primitives.
 * Intentionally placed in `src/components/` rather than `app/` so production routing stays unaffected.
 */
export function ComponentShowcase({ onBack }: { onBack?: () => void }) {
  const [search, setSearch] = useState('');
  const [textVal, setTextVal] = useState('');
  const [emailVal, setEmailVal] = useState('clinician@naivisense.com');
  const [phoneVal, setPhoneVal] = useState('+91 98765 43210');
  const [passwordVal, setPasswordVal] = useState('ClinicalPass#1');
  const [numericVal, setNumericVal] = useState('45');
  const [notesVal, setNotesVal] = useState('');
  const [discipline, setDiscipline] = useState<string>('ot');
  const [dateVal, setDateVal] = useState('2026-11-11');
  const [sheetOpen, setSheetOpen] = useState(false);
  const [dialogOpen, setDialogOpen] = useState(false);

  return (
    <Screen>
      <PageHeader
        eyebrow="Design System"
        title="Component Showcase"
        subtitle="NaiviSense Step 02 reusable clinical primitives"
        onBack={onBack}
        rightAction={
          <IconButton
            name="settings"
            variant="circular"
            accessibilityLabel="Preview settings"
            onPress={() => setSheetOpen(true)}
          />
        }
      />

      <NoticeBanner
        tone="teal"
        title="Tokenized Clinical System"
        message="All surfaces, typography, touch targets (>= 44px), and status badges inherit directly from Step 1 tokens."
      />

      <SectionHeader title="Buttons & Icon Actions" subtitle="All variants, sizes, and guard states" />
      <Card variant="standard">
        <View style={{ gap: space.sm }}>
          <Button label="Primary Clinical Action" onPress={() => {}} leadingIcon="check-circle" />
          <Button label="Secondary Action" variant="secondary" onPress={() => {}} leadingIcon="calendar" />
          <Button label="Outline Action" variant="outline" onPress={() => {}} trailingIcon="chevron-right" />
          <Button label="Ghost Action" variant="ghost" onPress={() => {}} />
          <Button label="Destructive Action" variant="destructive" onPress={() => {}} leadingIcon="trash" />
          <View style={{ flexDirection: 'row', gap: space.sm, flexWrap: 'wrap' }}>
            <Button label="Small" size="small" fullWidth={false} onPress={() => {}} />
            <Button label="Large" size="large" variant="secondary" fullWidth={false} onPress={() => {}} />
            <Button label="Submitting" loading fullWidth={false} onPress={() => {}} />
            <Button label="Disabled" disabled fullWidth={false} onPress={() => {}} />
          </View>
          <Divider label="Icon Buttons" spacing="sm" />
          <View style={{ flexDirection: 'row', gap: space.md, alignItems: 'center' }}>
            <IconButton name="plus" variant="standard" accessibilityLabel="Add" onPress={() => {}} />
            <IconButton name="calendar" variant="circular" accessibilityLabel="Schedule" onPress={() => {}} />
            <IconButton name="edit" variant="tinted" accessibilityLabel="Edit" onPress={() => {}} />
            <IconButton name="info" variant="ghost" accessibilityLabel="Info" onPress={() => {}} />
            <IconButton name="trash" variant="destructive" accessibilityLabel="Delete" onPress={() => {}} />
          </View>
        </View>
      </Card>

      <SectionHeader title="Cards & Surfaces" subtitle="Standard, interactive, metric, clinical, and status" />
      <Card
        variant="metric"
        eyebrow="Weekly Adherence"
        title="Home Care Compliance"
        metricValue="92%"
        metricUnit="23/25 tasks"
        metricDelta="+8% vs last wk"
        deltaTone="green"
        leadingIcon="trending-up"
      />
      <Card
        variant="clinical"
        clinicalCategoryAccent
        eyebrow="Clinical Psychology"
        title="Sensory Profile Milestone Review"
        subtitle="Prepared for multidisciplinary sign-off"
        description="Structured card styling uses hairline borders, Deep Ocean ink, and left-accent clinical indicators."
        leadingIcon="activity"
      />
      <Card
        variant="interactive"
        title="Interactive Care Record Card"
        subtitle="Tap to open detail sheet"
        leadingIcon="file-text"
        onPress={() => setSheetOpen(true)}
      />
      <Card
        variant="status"
        status="pending"
        title="Parent Attendance Confirmation"
        subtitle="Awaiting guardian check-in for Session 104"
      />
      <Card
        variant="information"
        title="Guidance Note"
        subtitle="Clinical summaries remain read-only once signed off by Lead Therapist."
        leadingIcon="info"
      />
      <Surface level="softTeal" padding="compact" style={{ marginBottom: layout.componentGap }}>
        <ProgressIndicator value={76} label="Individualized Care Goal Progress" />
      </Surface>

      <SectionHeader title="Status Badges & Identity" subtitle="Multi-role avatars and semantic statuses" />
      <Card variant="standard">
        <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: space.sm }}>
          {STATUS_SHOWCASE.map((s) => (
            <StatusBadge key={s} status={s} />
          ))}
          <Tag tone="purple" icon="shield">Clinical Category</Tag>
        </View>
        <Divider spacing="md" />
        <View style={{ gap: space.md }}>
          <UserIdentity name="Aarav Mehta" role="child" supportingText="5 yrs · Speech & Sensory Care" size="md" status="active" />
          <UserIdentity name="Dr. Rajesh Sharma" role="center_head" showRoleLabel status="approved" />
          <UserIdentity name="Priya Patel" role="therapist" supportingText="Occupational Therapist" />
          <UserIdentity name="Ananya Sen" role="lead_therapist" showRoleLabel />
          <UserIdentity name="Sneha Rao" role="dietician" showRoleLabel />
          <UserIdentity name="Dr. Arun Kumar" role="clinical_psychologist" showRoleLabel />
          <UserIdentity name="Vikram Mehta" role="parent" showRoleLabel />
          <UserIdentity name="NaiviSense Operator" role="platform_admin" showRoleLabel />
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: space.sm }}>
            <Avatar name="XS" size="xs" />
            <Avatar name="SM" size="sm" role="therapist" />
            <Avatar name="MD" size="md" role="child" />
            <Avatar name="LG" size="lg" role="center_head" status="active" />
            <Avatar name="XL" size="xl" role="clinical_psychologist" />
          </View>
        </View>
      </Card>

      <SectionHeader title="Clinical Form Controls" subtitle="Validated inputs, picker sheet, and date entry" />
      <Card variant="standard">
        <SearchField value={search} onChange={setSearch} placeholder="Filter children or sessions…" />
        <FormField
          label="Patient / Guardian Name"
          value={textVal}
          onChange={setTextVal}
          placeholder="Enter full legal name"
          required
          helperText="Matches official onboarding records"
        />
        <FormField
          label="Clinician Email"
          type="email"
          value={emailVal}
          onChange={setEmailVal}
        />
        <FormField
          label="Contact Number"
          type="phone"
          value={phoneVal}
          onChange={setPhoneVal}
        />
        <FormField
          label="Access Password"
          type="password"
          value={passwordVal}
          onChange={setPasswordVal}
        />
        <FormField
          label="Session Duration (minutes)"
          type="number"
          value={numericVal}
          onChange={setNumericVal}
          error={Number(numericVal) <= 0 ? 'Duration must be positive.' : null}
        />
        <SelectField
          label="Clinical Discipline"
          required
          value={discipline}
          options={DISCIPLINE_OPTIONS}
          onSelect={(v) => setDiscipline(v)}
          leadingIcon="activity"
          helperText="Opens adaptive mobile BottomSheet / tablet dialog"
        />
        <DateField
          label="Evaluation Date"
          required
          value={dateVal}
          onChange={setDateVal}
        />
        <FormField
          label="Clinical Observation Notes"
          type="multiline"
          value={notesVal}
          onChange={setNotesVal}
          placeholder="Document objective session milestones..."
        />
        <FormField
          label="Read-Only Centre Code"
          value="NVS-BLR-014"
          onChange={() => {}}
          disabled
          helperText="Assigned automatically by platform administration"
        />
      </Card>

      <SectionHeader title="Overlays & Feedback States" />
      <Card variant="standard">
        <View style={{ gap: space.sm }}>
          <Button label="Open BottomSheet Preview" variant="secondary" onPress={() => setSheetOpen(true)} />
          <Button label="Open Confirmation Dialog" variant="outline" onPress={() => setDialogOpen(true)} />
        </View>
        <Divider spacing="md" />
        <LoadingIndicator inline message="Synchronizing clinical schedule…" />
        <SkeletonPlaceholder variant="card" />
        <View style={{ height: space.sm }} />
        <ErrorState message="Sample recoverable sync error message." onRetry={() => {}} />
        <EmptyState
          title="No archived records"
          detail="Completed sessions from prior quarters appear here."
          icon="calendar"
        />
      </Card>

      <BottomSheet
        visible={sheetOpen}
        onClose={() => setSheetOpen(false)}
        title="BottomSheet Container"
        subtitle="Adapts cleanly across mobile and desktop viewports"
        footer={<Button label="Close Preview" onPress={() => setSheetOpen(false)} />}
      >
        <ProgressIndicator value={100} label="Component Readiness" tone="success" />
      </BottomSheet>

      <ConfirmationDialog
        visible={dialogOpen}
        title="Confirm Clinical Action?"
        message="This demonstrates an accessible modal confirmation dialog with restrained shadows."
        destructive
        confirmLabel="Confirm"
        cancelLabel="Cancel"
        onConfirm={() => setDialogOpen(false)}
        onCancel={() => setDialogOpen(false)}
      />
    </Screen>
  );
}
