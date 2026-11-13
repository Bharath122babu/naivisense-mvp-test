const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const {
  canRoleAccessPath,
  getSidebarGroupsForRole,
} = require('../dist-contracts/navigation/config.js');

test('reminders route is universally accessible to all authenticated roles', () => {
  const roles = [
    'parent',
    'therapist',
    'lead_therapist',
    'center_head',
    'dietician',
    'clinical_psychologist',
    'platform_admin',
  ];

  for (const role of roles) {
    assert.equal(
      canRoleAccessPath(role, '/reminders'),
      true,
      `Role ${role} must have access to /reminders`
    );
  }
});

test('sidebar navigation exposes reminders under care section across roles', () => {
  const headGroups = getSidebarGroupsForRole('center_head');
  const headCare = headGroups.find((g) => g.id === 'care');
  assert.ok(headCare, 'Center head care group must exist');
  assert.ok(
    headCare.items.some((item) => item.href === '/(app)/reminders'),
    'Center head care section must include /reminders'
  );

  const parentGroups = getSidebarGroupsForRole('parent');
  const parentCare = parentGroups.find((g) => g.id === 'care');
  assert.ok(parentCare, 'Parent care group must exist');
  assert.ok(
    parentCare.items.some((item) => item.href === '/(app)/reminders'),
    'Parent care section must include /reminders'
  );
});

test('reminder repository methods are declared and type-safe in repositories.ts', () => {
  const repoFile = path.resolve(__dirname, '../src/data/repositories.ts');
  assert.ok(fs.existsSync(repoFile), 'repositories.ts must exist');
  const code = fs.readFileSync(repoFile, 'utf8');

  assert.ok(code.includes('reminders: {'), 'data.reminders namespace must exist');
  assert.ok(code.includes('preferences: () =>'), 'data.reminders.preferences must be declared');
  assert.ok(code.includes('updatePreferences: (updates:'), 'data.reminders.updatePreferences must be declared');
  assert.ok(code.includes('registerDeviceToken: (token: string,'), 'data.reminders.registerDeviceToken must be declared');
  assert.ok(code.includes('unregisterDeviceToken: (token: string)'), 'data.reminders.unregisterDeviceToken must be declared');
  assert.ok(code.includes('list: (category?: string,'), 'data.reminders.list must be declared');
  assert.ok(code.includes('reschedule: (reminderId: string,'), 'data.reminders.reschedule must be declared');
  assert.ok(code.includes('cancel: (reminderId: string)'), 'data.reminders.cancel must be declared');
  assert.ok(code.includes('escalations: (status?: string)'), 'data.reminders.escalations must be declared');
  assert.ok(code.includes('acknowledgeEscalation: (escalationId: string,'), 'data.reminders.acknowledgeEscalation must be declared');
  assert.ok(code.includes('resolveEscalation: (escalationId: string,'), 'data.reminders.resolveEscalation must be declared');
  assert.ok(code.includes('policies: () =>'), 'data.reminders.policies must be declared');
  assert.ok(code.includes('updatePolicy: (policyType: string,'), 'data.reminders.updatePolicy must be declared');
});

test('domain types for smart reminders and escalations are exported', () => {
  const domainFile = path.resolve(__dirname, '../src/data/domain.ts');
  const code = fs.readFileSync(domainFile, 'utf8');

  assert.ok(code.includes('export interface NotificationPreferenceItem'), 'NotificationPreferenceItem must be defined');
  assert.ok(code.includes('export interface DevicePushTokenItem'), 'DevicePushTokenItem must be defined');
  assert.ok(code.includes('export interface SmartReminderItem'), 'SmartReminderItem must be defined');
  assert.ok(code.includes('export interface EscalationPolicyItem'), 'EscalationPolicyItem must be defined');
  assert.ok(code.includes('export interface EscalationEventItem'), 'EscalationEventItem must be defined');
});

test('reminders screen complies with healthcare UI hygiene and design tokens', () => {
  const screenFile = path.resolve(__dirname, '../app/(app)/reminders.tsx');
  assert.ok(fs.existsSync(screenFile), 'reminders.tsx must exist');
  const code = fs.readFileSync(screenFile, 'utf8');

  // Zero raw alert calls
  assert.ok(!code.includes('Alert.alert('), 'Must not use raw Alert.alert');

  // Proper tokens used
  assert.ok(code.includes('colors.primary'), 'Must use primary color token');
  assert.ok(code.includes('colors.textPrimary'), 'Must use textPrimary color token');
  assert.ok(code.includes('colors.textSecondary'), 'Must use textSecondary color token');
  assert.ok(code.includes('colors.background'), 'Must use background color token');

  // Tab navigation features
  assert.ok(code.includes('preferences'), 'Must support preferences tab');
  assert.ok(code.includes('reminders'), 'Must support reminders tab');
  assert.ok(code.includes('escalations'), 'Must support escalations tab');
  assert.ok(code.includes('policies'), 'Must support policies tab');

  // Modals & Safeguards
  assert.ok(code.includes('Acknowledge Clinical SLA Escalation'), 'Must support supervisory acknowledgement dialog');
  assert.ok(code.includes('Resolve Clinical Escalation'), 'Must support resolution dialog');
  assert.ok(code.includes('Quiet Hours & Timezone'), 'Must support quiet hours configuration');
});
