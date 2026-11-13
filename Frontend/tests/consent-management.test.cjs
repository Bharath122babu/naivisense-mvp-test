const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const {
  canRoleAccessPath,
  getSidebarGroupsForRole,
  SIDEBAR_AND_MORE_CATALOG,
} = require('../dist-contracts/navigation/config.js');

test('consent route allows parents, clinicians, and center leadership', () => {
  // Parents are primary actors for granting and withdrawing consent
  assert.equal(canRoleAccessPath('parent', '/consent'), true, 'Parents must access /consent');

  // Clinicians and centre heads can review consent status and handle disputes
  assert.equal(canRoleAccessPath('center_head', '/consent'), true, 'Center heads must access /consent');
  assert.equal(canRoleAccessPath('lead_therapist', '/consent'), true, 'Lead therapists must access /consent');
  assert.equal(canRoleAccessPath('therapist', '/consent'), true, 'Therapists must access /consent');
  assert.equal(canRoleAccessPath('dietician', '/consent'), true, 'Dieticians must access /consent');
  assert.equal(canRoleAccessPath('clinical_psychologist', '/consent'), true, 'Psychologists must access /consent');
  assert.equal(canRoleAccessPath('platform_admin', '/consent'), true, 'Platform admins must access /consent');
});

test('sidebar navigation surfaces consent module in care section for parents and staff', () => {
  const parentGroups = getSidebarGroupsForRole('parent');
  const parentCare = parentGroups.find((g) => g.id === 'care');
  assert.ok(parentCare, 'Parent must have care sidebar group');
  assert.ok(
    parentCare.items.some((item) => item.href === '/(app)/consent'),
    'Parent care section must include /consent'
  );

  const headGroups = getSidebarGroupsForRole('center_head');
  const headCare = headGroups.find((g) => g.id === 'care');
  assert.ok(headCare, 'Center head must have care sidebar group');
  assert.ok(
    headCare.items.some((item) => item.href === '/(app)/consent'),
    'Center head care section must include /consent'
  );
});

test('consent repository methods are declared and type-safe in repositories.ts', () => {
  const repoFile = path.resolve(__dirname, '../src/data/repositories.ts');
  assert.ok(fs.existsSync(repoFile), 'repositories.ts must exist');
  const code = fs.readFileSync(repoFile, 'utf8');

  assert.ok(code.includes('consent: {'), 'data.consent namespace must exist');
  assert.ok(code.includes('policies: () =>'), 'data.consent.policies must be declared');
  assert.ok(code.includes('overview: (childId: string)'), 'data.consent.overview must be declared');
  assert.ok(code.includes('grant: (childId: string,'), 'data.consent.grant must be declared');
  assert.ok(code.includes('decline: (childId: string,'), 'data.consent.decline must be declared');
  assert.ok(code.includes('withdraw: (childId: string,'), 'data.consent.withdraw must be declared');
  assert.ok(code.includes('history: (childId: string)'), 'data.consent.history must be declared');
  assert.ok(code.includes('guardianship: (childId: string)'), 'data.consent.guardianship must be declared');
  assert.ok(code.includes('dispute: (childId: string,'), 'data.consent.dispute must be declared');
  assert.ok(code.includes('resolve: (childId: string,'), 'data.consent.resolve must be declared');
});

test('consent screen source file complies with healthcare design and hygiene', () => {
  const consentFile = path.resolve(__dirname, '../app/(app)/consent.tsx');
  assert.ok(fs.existsSync(consentFile), 'app/(app)/consent.tsx must exist');

  const content = fs.readFileSync(consentFile, 'utf8');

  // Verify zero hardcoded Alert.alert
  assert.equal(content.includes('Alert.alert'), false, 'consent.tsx must not use Alert.alert()');

  // Verify safe back navigation
  assert.equal(content.includes('useSafeBack'), true, 'consent.tsx must use useSafeBack()');
  assert.equal(content.includes('router.back('), false, 'consent.tsx must not call raw router.back()');

  // Verify granular categories and non-bundled consent
  assert.ok(content.includes('clinical_service'), 'Must reference clinical_service domain');
  assert.ok(content.includes('photo_video'), 'Must reference photo_video domain');
  assert.ok(content.includes('ai_processing'), 'Must reference ai_processing domain');
  assert.ok(content.includes('CATEGORY_IMPACTS'), 'Must provide clear impact warnings for withdrawal');

  // Verify mandatory withdrawal reason of min 5 chars
  assert.ok(content.includes('.length < 5'), 'Must enforce minimum 5-character reason for withdrawal');

  // Verify legal authority verification and dispute workflow
  assert.ok(content.includes('guardianship'), 'Must handle guardian verification status');
  assert.ok(content.includes('disputeModalOpen'), 'Must provide guardianship dispute flow');
  assert.ok(content.includes('resolveModalOpen'), 'Must provide dispute resolution flow for center heads');
});
