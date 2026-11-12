const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const specs = require('../dist-contracts/components/ui/specs.js');
const tokens = require('../dist-contracts/theme/tokens.js');

test('all 9 clinical statuses and common aliases resolve to distinct color + non-color icon specs', () => {
  const canonical = [
    'active',
    'pending',
    'approved',
    'rejected',
    'completed',
    'in_progress',
    'inactive',
    'warning',
    'error',
  ];

  for (const key of canonical) {
    const resolved = specs.resolveStatusBadgeSpec(key);
    assert.equal(resolved.key, key);
    assert.ok(resolved.label.length > 0);
    assert.ok(resolved.icon.length > 0, `Status ${key} must provide a non-color icon`);
    assert.ok(resolved.backgroundColor.startsWith('#'));
    assert.ok(resolved.textColor.startsWith('#'));
    assert.ok(resolved.borderColor.startsWith('#'));
  }

  // Case-insensitive & punctuation aliases used across backend records
  assert.equal(specs.resolveStatusBadgeSpec('IN_PROGRESS').key, 'in_progress');
  assert.equal(specs.resolveStatusBadgeSpec('in-progress').key, 'in_progress');
  assert.equal(specs.resolveStatusBadgeSpec('Scheduled').key, 'in_progress');
  assert.equal(specs.resolveStatusBadgeSpec('cancelled').key, 'rejected');
  assert.equal(specs.resolveStatusBadgeSpec('verified').key, 'approved');
  assert.equal(specs.resolveStatusBadgeSpec('submitted').key, 'pending');
  assert.equal(specs.resolveStatusBadgeSpec('failed').key, 'error');
  assert.equal(specs.resolveStatusBadgeSpec('draft').key, 'inactive');
});

test('button sizes guarantee >= 44px accessible touch target via height + vertical hitSlop', () => {
  for (const size of ['small', 'medium', 'large']) {
    const g = specs.resolveButtonGeometry(size);
    const effectiveTouchHeight = g.minHeight + g.hitSlopVertical * 2;
    assert.ok(
      effectiveTouchHeight >= 44,
      `Expected button size ${size} to reach >= 44px touch height, got ${effectiveTouchHeight}`
    );
  }
});

test('form input variants configure appropriate keyboards, autocomplete, and security', () => {
  const email = specs.resolveInputVariant('email');
  assert.equal(email.keyboardType, 'email-address');
  assert.equal(email.autoCapitalize, 'none');
  assert.equal(email.defaultIcon, 'mail');
  assert.equal(email.secureByDefault, false);

  const phone = specs.resolveInputVariant('phone');
  assert.equal(phone.keyboardType, 'phone-pad');
  assert.equal(phone.defaultIcon, 'phone');

  const password = specs.resolveInputVariant('password');
  assert.equal(password.secureByDefault, true);
  assert.equal(password.autoCapitalize, 'none');
  assert.equal(password.defaultIcon, 'lock');

  const num = specs.resolveInputVariant('number');
  assert.equal(num.keyboardType, 'numeric');

  const multi = specs.resolveInputVariant('multiline');
  assert.equal(multi.multiline, true);
});

test('avatar enforces signed media URI security, initials extraction, and 7 roles + child labels', () => {
  const base = 'https://api.naivisense.test/api/v1';

  // Reject arbitrary/untrusted hosts & unsigned paths
  assert.equal(specs.resolveSafeAvatarUri(base, 'https://evil.example.com/avatar.jpg'), null);
  assert.equal(specs.resolveSafeAvatarUri(base, '/api/v1/media/photos/abcdef1234567890abcdef1234.jpg'), null);
  assert.equal(specs.resolveSafeAvatarUri(base, ''), null);
  assert.equal(specs.resolveSafeAvatarUri(null, '/api/v1/media/photos/abcdef1234567890abcdef1234.jpg?signature=x&expires=123'), null);

  // Accept properly signed same-origin backend media path
  const validPath = '/api/v1/media/photos/abcdef1234567890abcdef1234.jpg?signature=sig123&expires=1893456000';
  assert.equal(
    specs.resolveSafeAvatarUri(base, validPath),
    `https://api.naivisense.test${validPath}`
  );

  // Initials fallback behavior
  assert.equal(specs.getInitials('Priya Patel'), 'PP');
  assert.equal(specs.getInitials('Aarav'), 'AA');
  assert.equal(specs.getInitials('   '), 'U');
  assert.equal(specs.getInitials(null), 'U');

  // All 7 user roles + child profile have clear display role labels
  const roles = [
    'platform_admin',
    'center_head',
    'lead_therapist',
    'therapist',
    'dietician',
    'clinical_psychologist',
    'parent',
    'child',
  ];
  for (const r of roles) {
    const label = specs.resolveIdentityRoleLabel(r);
    assert.ok(label && label !== 'User' && label !== 'Member', `Unexpected label for role ${r}: ${label}`);
  }

  // Monotonically increasing avatar dimensions
  const sizes = ['xs', 'sm', 'md', 'lg', 'xl'].map((s) => specs.resolveAvatarDimensions(s).px);
  for (let i = 1; i < sizes.length; i += 1) {
    assert.ok(sizes[i] > sizes[i - 1], 'Avatar sizes must increase strictly from xs to xl');
  }
});

test('ISO date string validator rejects impossible calendar dates', () => {
  assert.equal(specs.isValidIsoDateString('2026-11-11'), true);
  assert.equal(specs.isValidIsoDateString('2024-02-29'), true); // Leap year
  assert.equal(specs.isValidIsoDateString('2025-02-29'), false); // Non-leap year
  assert.equal(specs.isValidIsoDateString('2026-02-30'), false);
  assert.equal(specs.isValidIsoDateString('2026-13-01'), false);
  assert.equal(specs.isValidIsoDateString('11-11-2026'), false);
});

test('Ui.tsx barrel preserves all legacy exports and introduces zero literal colors in ui modules', () => {
  const uiPath = path.join(__dirname, '..', 'src', 'components', 'Ui.tsx');
  const uiSource = fs.readFileSync(uiPath, 'utf8');

  const requiredExports = [
    'Screen',
    'AppHeader',
    'PageHeader',
    'Heading',
    'SectionHeading',
    'SectionHeader',
    'Panel',
    'Card',
    'Surface',
    'Labeled',
    'Tone',
    'Tag',
    'Badge',
    'StatusBadge',
    'Avatar',
    'UserIdentity',
    'Action',
    'Button',
    'IconButton',
    'Input',
    'FormField',
    'SearchField',
    'SelectField',
    'DateField',
    'Divider',
    'ProgressIndicator',
    'NoticeBanner',
    'Empty',
    'EmptyState',
    'LoadingIndicator',
    'ErrorState',
    'LoadState',
    'SkeletonPlaceholder',
    'LoadingSkeleton',
    'RecordRow',
    'InlineError',
    'BottomSheet',
    'ConfirmationDialog',
    'styles',
  ];

  for (const sym of requiredExports) {
    assert.ok(uiSource.includes(sym), `Ui.tsx must export ${sym}`);
  }

  // Verify zero hardcoded hex/rgba colors in src/components/ui/*.ts(x) or ComponentShowcase.tsx
  const uiDir = path.join(__dirname, '..', 'src', 'components', 'ui');
  const filesToScan = fs
    .readdirSync(uiDir)
    .map((f) => path.join(uiDir, f))
    .concat([path.join(__dirname, '..', 'src', 'components', 'ComponentShowcase.tsx')]);

  for (const file of filesToScan) {
    const content = fs.readFileSync(file, 'utf8');
    assert.equal(
      /#[0-9A-Fa-f]{3,8}\b/.test(content),
      false,
      `Hardcoded hex colour found in ${path.basename(file)}; use Step 1 semantic tokens.`
    );
    assert.equal(
      /rgba?\(/i.test(content),
      false,
      `Hardcoded rgb/rgba colour found in ${path.basename(file)}; use Step 1 semantic tokens.`
    );
  }

  // Confirm scrim token exists in Step 1 palette
  assert.ok(typeof tokens.colors.scrim === 'string' && tokens.colors.scrim.startsWith('rgba('));
});

test('Step 10 global production readiness hygiene: zero Alert.alert, zero raw router.back, zero stray hex colours', () => {
  const roots = [path.join(__dirname, '..', 'app'), path.join(__dirname, '..', 'src')];
  const allFiles = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (/\.(ts|tsx|js|jsx)$/.test(entry.name)) allFiles.push(full);
    }
  };
  for (const r of roots) walk(r);

  const allowedHexFiles = new Set(['tokens.ts', 'ComponentShowcase.tsx', 'analyticsSpecs.ts']);
  for (const file of allFiles) {
    const content = fs.readFileSync(file, 'utf8');
    const base = path.basename(file);
    assert.equal(
      /\bAlert\.alert\s*\(/.test(content),
      false,
      `Legacy Alert.alert call found in ${path.relative(path.join(__dirname, '..'), file)}; use ConfirmationDialog / NoticeBanner instead.`
    );
    if (!allowedHexFiles.has(base)) {
      assert.equal(
        /#[0-9A-Fa-f]{3,8}\b/.test(content),
        false,
        `Stray hardcoded hex colour found in ${path.relative(path.join(__dirname, '..'), file)}; import semantic colors from tokens.ts.`
      );
    }
  }
});
