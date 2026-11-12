const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const nav = require('../dist-contracts/navigation/config.js');

const SAMPLE_ID = '507f1f77bcf86cd799439011';

function walkTsx(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) return walkTsx(full);
    return entry.name.endsWith('.tsx') ? [full] : [];
  });
}

test('all 7 roles have valid mobile primary tabs (<= 5), no duplicates, and strict RBAC', () => {
  for (const role of nav.ALL_ROLES) {
    const tabs = nav.ROLE_PRIMARY_NAV[role];
    assert.ok(Array.isArray(tabs) && tabs.length >= 3 && tabs.length <= 5, `${role} tab count invalid`);
    assert.equal(tabs[0].href, '/(app)', `${role} first tab must be Home`);
    assert.equal(tabs[tabs.length - 1].href, '/(app)/more', `${role} last tab must be More`);

    const hrefs = tabs.map((t) => t.href);
    assert.equal(new Set(hrefs).size, hrefs.length, `${role} primary tabs contain duplicate hrefs`);

    for (const tab of tabs) {
      assert.equal(
        nav.canRoleAccessPath(role, tab.href),
        true,
        `${role} primary tab ${tab.href} violates route RBAC`
      );
    }
  }
});

test('sidebar and More menu groups expose zero unauthorized destinations (including fixed platform_admin /reference-jobs)', () => {
  for (const role of nav.ALL_ROLES) {
    const sidebarGroups = nav.getSidebarGroupsForRole(role);
    const moreGroups = nav.getMoreMenuGroupsForRole(role);

    assert.ok(sidebarGroups.length >= 1, `${role} sidebar must have groups`);
    assert.ok(moreGroups.length >= 1, `${role} More menu must have groups`);

    const sidebarHrefs = [];
    for (const group of sidebarGroups) {
      for (const item of group.items) {
        sidebarHrefs.push(item.href);
        assert.equal(
          nav.canRoleAccessPath(role, item.href),
          true,
          `${role} sidebar item ${item.href} must be authorized`
        );
      }
    }
    assert.equal(
      new Set(sidebarHrefs).size,
      sidebarHrefs.length,
      `${role} sidebar contains duplicate hrefs`
    );

    for (const group of moreGroups) {
      for (const item of group.items) {
        assert.notEqual(item.href, '/(app)', `${role} More menu should not duplicate Home`);
        assert.equal(
          nav.canRoleAccessPath(role, item.href),
          true,
          `${role} More menu item ${item.href} must be authorized`
        );
      }
    }
  }

  // Explicitly verify platform_admin cannot reach tenant routes or /reference-jobs
  const adminSidebarHrefs = nav
    .getSidebarGroupsForRole('platform_admin')
    .flatMap((g) => g.items.map((i) => i.href));
  assert.ok(!adminSidebarHrefs.includes('/(app)/reference-jobs'));
  assert.ok(!adminSidebarHrefs.includes('/(app)/children'));
  assert.ok(!adminSidebarHrefs.includes('/(app)/payments'));
  assert.ok(adminSidebarHrefs.includes('/(app)/centres'));
  assert.equal(nav.canRoleAccessPath('platform_admin', '/(app)/reference-jobs'), false);
  assert.equal(nav.canRoleAccessPath('platform_admin', '/(app)/children'), false);
  assert.equal(nav.canRoleAccessPath('platform_admin', '/(app)/centres'), true);
});

test('path normalization, header metadata resolution, and static vs dynamic route ordering work deterministically', () => {
  assert.equal(nav.normalizeAppPath('/(app)'), '/');
  assert.equal(nav.normalizeAppPath('/(app)/'), '/');
  assert.equal(nav.normalizeAppPath('/(app)/children/'), '/children');
  assert.equal(nav.normalizeAppPath('/child/new?draft=1'), '/child/new');
  assert.equal(nav.normalizeAppPath('/(app)/members/index'), '/members');

  const childCreate = nav.resolveRouteHeaderMeta('center_head', '/child/new');
  assert.equal(childCreate.title, 'Child Enrolment');
  assert.equal(childCreate.showBackOnDesktop, true);

  const childDetail = nav.resolveRouteHeaderMeta('therapist', `/child/${SAMPLE_ID}`);
  assert.equal(childDetail.title, 'Child Record');
  assert.equal(childDetail.fallbackBackHref, '/(app)/children');

  const therapistWorkspace = nav.resolveRouteHeaderMeta('therapist', '/workspace');
  assert.equal(therapistWorkspace.title, 'Clinical Workspace');
  const dieticianWorkspace = nav.resolveRouteHeaderMeta('dietician', '/workspace');
  assert.equal(dieticianWorkspace.title, 'Diet Plans');
  const psychologistWorkspace = nav.resolveRouteHeaderMeta('clinical_psychologist', '/workspace');
  assert.equal(psychologistWorkspace.title, 'Assessments');
});

test('active tab highlighting adapts cleanly between Mobile bottom bar and Desktop sidebar', () => {
  const parentMobileHrefs = nav.ROLE_PRIMARY_NAV.parent.map((x) => x.href);
  const headMobileHrefs = nav.ROLE_PRIMARY_NAV.center_head.map((x) => x.href);
  const headSidebarHrefs = nav
    .getSidebarGroupsForRole('center_head')
    .flatMap((g) => g.items.map((i) => i.href));

  // Parent has Children pinned on bottom bar -> /child/:id lights up Children
  assert.equal(
    nav.resolveActiveNavHref('parent', `/child/${SAMPLE_ID}`, parentMobileHrefs),
    '/(app)/children'
  );

  // Centre Head does not pin Children on mobile bottom bar -> falls back to More on mobile,
  // while lighting up Children Directory directly in desktop sidebar
  assert.equal(
    nav.resolveActiveNavHref('center_head', `/child/${SAMPLE_ID}`, headMobileHrefs),
    '/(app)/more'
  );
  assert.equal(
    nav.resolveActiveNavHref('center_head', `/child/${SAMPLE_ID}`, headSidebarHrefs),
    '/(app)/children'
  );

  // Notifications & Profile light up their own sidebar rows, and leave mobile bottom tabs clean
  assert.equal(
    nav.resolveActiveNavHref('parent', '/notifications', parentMobileHrefs),
    ''
  );
  assert.equal(
    nav.resolveActiveNavHref('center_head', '/notifications', headSidebarHrefs),
    '/(app)/notifications'
  );
});

test('role guard rejects unauthorized deep links across clinical and administrative routes', () => {
  assert.equal(nav.canRoleAccessPath('parent', '/centre'), false);
  assert.equal(nav.canRoleAccessPath('parent', '/child/new'), false);
  assert.equal(nav.canRoleAccessPath('parent', '/assessment/new'), false);
  assert.equal(nav.canRoleAccessPath('parent', '/payments'), true);

  assert.equal(nav.canRoleAccessPath('therapist', '/assessment/new'), true);
  assert.equal(nav.canRoleAccessPath('therapist', '/diet/new'), true);
  assert.equal(nav.canRoleAccessPath('therapist', '/session/new'), true);
  assert.equal(nav.canRoleAccessPath('therapist', '/payments'), false);

  assert.equal(nav.canRoleAccessPath('center_head', '/admin-child/' + SAMPLE_ID), true);
  assert.equal(nav.canRoleAccessPath('center_head', '/members/new'), true);
  assert.equal(nav.canRoleAccessPath('center_head', '/assessment/new'), false);
  assert.equal(nav.canRoleAccessPath('center_head', '/diet/new'), false);
});

test('safe back resolution provides valid parent workflow fallbacks on cold-start detail routes', () => {
  assert.equal(nav.resolveSafeBackHref(`/child/${SAMPLE_ID}`, 'parent'), '/(app)/children');
  assert.equal(nav.resolveSafeBackHref('/child/new', 'center_head'), '/(app)/children');
  assert.equal(nav.resolveSafeBackHref(`/session/${SAMPLE_ID}`, 'therapist'), '/(app)/sessions');
  assert.equal(nav.resolveSafeBackHref(`/video/${SAMPLE_ID}`, 'parent'), '/(app)/videos');
  assert.equal(nav.resolveSafeBackHref('/diet/new', 'dietician'), '/(app)/diet/requests');
  assert.equal(nav.resolveSafeBackHref('/members/new', 'center_head'), '/(app)/members');
});

test('Shell chrome enforces tokenized palette, reduced-motion, confirmed logout, socket cleanup, and zero raw router.back() in (app)', () => {
  const root = path.join(__dirname, '..');
  const shellSrc = fs.readFileSync(path.join(root, 'src', 'components', 'Shell.tsx'), 'utf8');
  const ctxSrc = fs.readFileSync(path.join(root, 'src', 'components', 'ShellContext.tsx'), 'utf8');

  for (const [name, src] of [
    ['Shell.tsx', shellSrc],
    ['ShellContext.tsx', ctxSrc],
  ]) {
    assert.equal(/#[0-9A-Fa-f]{3,8}\b/.test(src), false, `Hardcoded hex found in ${name}`);
    assert.equal(/rgba?\(/i.test(src), false, `Hardcoded rgb/rgba found in ${name}`);
  }

  assert.ok(shellSrc.includes('useReducedMotion'), 'Shell must honor OS reduced motion');
  assert.ok(shellSrc.includes('ConfirmationDialog'), 'Shell must confirm sign-out safely across Web and Native');
  assert.ok(shellSrc.includes('socketService.on'), 'Shell must sync notification updates cleanly');
  assert.ok(shellSrc.includes('unsubReconnect()') && shellSrc.includes('unsubNotice()'), 'Shell must clean up socket listeners');

  const appDir = path.join(root, 'app', '(app)');
  const appScreens = walkTsx(appDir);
  const rawBackFiles = appScreens
    .filter((f) => /router\.back\s*\(/.test(fs.readFileSync(f, 'utf8')))
    .map((f) => path.relative(appDir, f));

  assert.deepEqual(
    rawBackFiles,
    [],
    `Found unguarded router.back() calls in app/(app): ${rawBackFiles.join(', ')}`
  );
});
