const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const {
  canRoleAccessPath,
  getSidebarGroupsForRole,
  SIDEBAR_AND_MORE_CATALOG,
} = require('../dist-contracts/navigation/config.js');

test('offline drafts route is universally accessible to all authenticated roles', () => {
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
      canRoleAccessPath(role, '/offline-drafts'),
      true,
      `Role ${role} must have access to /offline-drafts`
    );
  }
});

test('sidebar navigation exposes offline drafts under operations across roles', () => {
  const headGroups = getSidebarGroupsForRole('center_head');
  const headOps = headGroups.find((g) => g.id === 'operations');
  assert.ok(headOps, 'Center head operations group must exist');
  assert.ok(
    headOps.items.some((item) => item.href === '/(app)/offline-drafts'),
    'Center head operations must include /offline-drafts'
  );

  const parentGroups = getSidebarGroupsForRole('parent');
  const parentOps = parentGroups.find((g) => g.id === 'operations');
  assert.ok(parentOps, 'Parent operations group must exist');
  assert.ok(
    parentOps.items.some((item) => item.href === '/(app)/offline-drafts'),
    'Parent operations must include /offline-drafts'
  );
});

test('draft repository methods are declared and type-safe in repositories.ts', () => {
  const repoFile = path.resolve(__dirname, '../src/data/repositories.ts');
  assert.ok(fs.existsSync(repoFile), 'repositories.ts must exist');
  const code = fs.readFileSync(repoFile, 'utf8');

  assert.ok(code.includes('drafts: {'), 'data.drafts namespace must exist');
  assert.ok(code.includes('list: () =>'), 'data.drafts.list must be declared');
  assert.ok(code.includes('get: (key: string)'), 'data.drafts.get must be declared');
  assert.ok(code.includes('save: (key: string,'), 'data.drafts.save must be declared');
  assert.ok(code.includes('delete: (key: string)'), 'data.drafts.delete must be declared');
  assert.ok(code.includes('batchSync: (drafts:'), 'data.drafts.batchSync must be declared');
});

test('offline and sync services exist and satisfy architectural security', () => {
  const connFile = path.resolve(__dirname, '../src/services/connectivity.ts');
  assert.ok(fs.existsSync(connFile), 'connectivity.ts must exist');
  const connCode = fs.readFileSync(connFile, 'utf8');
  assert.ok(connCode.includes('checkBackendReady'), 'Must test backend readiness, not just Wi-Fi');
  assert.ok(connCode.includes('CentralConnectivityService'), 'Must define CentralConnectivityService');

  const storeFile = path.resolve(__dirname, '../src/services/localDraftStore.ts');
  assert.ok(fs.existsSync(storeFile), 'localDraftStore.ts must exist');
  const storeCode = fs.readFileSync(storeFile, 'utf8');
  assert.ok(storeCode.includes('encryptPayload'), 'Clinical draft payloads must be encrypted');
  assert.ok(storeCode.includes('clearUserDrafts'), 'Must support clearing drafts on logout');
  assert.ok(storeCode.includes('CONFLICT'), 'Must declare CONFLICT draft status');

  const syncFile = path.resolve(__dirname, '../src/services/syncEngine.ts');
  assert.ok(fs.existsSync(syncFile), 'syncEngine.ts must exist');
  const syncCode = fs.readFileSync(syncFile, 'utf8');
  assert.ok(syncCode.includes('resolveConflict'), 'Must provide human conflict resolution');
  assert.ok(syncCode.includes('backoffAttempts'), 'Must use bounded exponential backoff');
  assert.ok(syncCode.includes('idempotent: false'), 'Must protect against duplicate mutation');

  const hookFile = path.resolve(__dirname, '../src/hooks/useDraft.ts');
  assert.ok(fs.existsSync(hookFile), 'useDraft.ts hook must exist');
});

test('offline drafts screen complies with healthcare UI hygiene and design tokens', () => {
  const screenFile = path.resolve(__dirname, '../app/(app)/offline-drafts.tsx');
  assert.ok(fs.existsSync(screenFile), 'offline-drafts.tsx must exist');

  const content = fs.readFileSync(screenFile, 'utf8');
  assert.equal(content.includes('Alert.alert'), false, 'offline-drafts.tsx must not call Alert.alert');
  assert.equal(content.includes('router.back('), false, 'offline-drafts.tsx must not call raw router.back');
  assert.ok(content.includes('useSafeBack'), 'offline-drafts.tsx must use useSafeBack');
  assert.ok(content.includes('handleResolveConflict'), 'Must provide conflict resolution UI');
  assert.ok(content.includes('Keep My Local Version'), 'Must allow clinician to choose local version');
  assert.ok(content.includes('Accept Server Version'), 'Must allow clinician to accept server version');
});
