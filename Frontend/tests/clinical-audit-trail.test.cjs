const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const {
  canRoleAccessPath,
  getSidebarGroupsForRole,
  SIDEBAR_AND_MORE_CATALOG,
} = require('../dist-contracts/navigation/config.js');

test('clinical audit route enforces strict role-based access control (RBAC)', () => {
  // Authorized clinical and administrative roles
  assert.equal(canRoleAccessPath('center_head', '/audit'), true);
  assert.equal(canRoleAccessPath('lead_therapist', '/audit'), true);
  assert.equal(canRoleAccessPath('therapist', '/audit'), true);
  assert.equal(canRoleAccessPath('dietician', '/audit'), true);
  assert.equal(canRoleAccessPath('clinical_psychologist', '/audit'), true);
  assert.equal(canRoleAccessPath('platform_admin', '/audit'), true);

  // Parents are strictly blocked from accessing the audit trail and revision history
  assert.equal(canRoleAccessPath('parent', '/audit'), false);
});

test('sidebar navigation surfaces audit module only to authorized clinical roles', () => {
  const headGroups = getSidebarGroupsForRole('center_head');
  const headOps = headGroups.find((g) => g.id === 'operations');
  assert.ok(headOps, 'Center head must have operations sidebar group');
  assert.ok(
    headOps.items.some((item) => item.href === '/(app)/audit'),
    'Center head operations must include /audit'
  );

  const parentGroups = getSidebarGroupsForRole('parent');
  const parentOps = parentGroups.find((g) => g.id === 'operations');
  if (parentOps) {
    assert.equal(
      parentOps.items.some((item) => item.href === '/(app)/audit'),
      false,
      'Parent operations sidebar must never expose /audit'
    );
  }
});

test('audit repository methods are declared and type-safe in repositories.ts', () => {
  const repoFile = path.resolve(__dirname, '../src/data/repositories.ts');
  assert.ok(fs.existsSync(repoFile), 'repositories.ts must exist');
  const code = fs.readFileSync(repoFile, 'utf8');

  assert.ok(code.includes('audit: {'), 'data.audit namespace must exist');
  assert.ok(code.includes('logs: (params?:'), 'data.audit.logs must be declared');
  assert.ok(code.includes('one: (id: string)'), 'data.audit.one must be declared');
  assert.ok(code.includes('revisions: (resource: string,'), 'data.audit.revisions must be declared');
  assert.ok(code.includes('diff: (resource: string,'), 'data.audit.diff must be declared');
  assert.ok(code.includes('restore: (resource: string,'), 'data.audit.restore must be declared');
});

test('audit screen source file exists and complies with security and hygiene', () => {
  const auditFile = path.resolve(__dirname, '../app/(app)/audit.tsx');
  assert.ok(fs.existsSync(auditFile), 'app/(app)/audit.tsx must exist');

  const content = fs.readFileSync(auditFile, 'utf8');

  // Verify zero hardcoded Alert.alert
  assert.equal(content.includes('Alert.alert'), false, 'audit.tsx must not use Alert.alert()');

  // Verify safe back navigation
  assert.equal(content.includes('useSafeBack'), true, 'audit.tsx must use useSafeBack()');
  assert.equal(content.includes('router.back('), false, 'audit.tsx must not call raw router.back()');

  // Verify Parent role restrictions are enforced in UI
  assert.ok(content.includes("userRole === 'parent'"), 'audit.tsx must check for parent role');
  assert.ok(content.includes('Access Restricted'), 'audit.tsx must display Access Restricted for parents');
});
