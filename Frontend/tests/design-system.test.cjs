const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const tokens = require('../dist-contracts/theme/tokens.js');

function luminance(hex) {
  const rgb = hex
    .replace('#', '')
    .match(/.{2}/g)
    .map((x) => parseInt(x, 16) / 255)
    .map((c) => (c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)));
  return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
}

function contrastRatio(fg, bg) {
  const l1 = luminance(fg);
  const l2 = luminance(bg);
  return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
}

test('brand and semantic colour tokens match specification', () => {
  assert.equal(tokens.colors.primary, '#163F56');
  assert.equal(tokens.colors.accent, '#0F766E');
  assert.equal(tokens.colors.textPrimary, '#172B3A');
  assert.equal(tokens.colors.textSecondary, '#586C79');
  assert.equal(tokens.colors.background, '#F5F8FA');
  assert.equal(tokens.colors.surface, '#FFFFFF');
  assert.equal(tokens.colors.surfaceSecondary, '#EAF2F6');
  assert.equal(tokens.colors.surfaceSoftTeal, '#E7F4F0');
  assert.equal(tokens.colors.border, '#DCE6EB');
  assert.equal(tokens.colors.success, '#26785F');
  assert.equal(tokens.colors.warning, '#9A6418');
  assert.equal(tokens.colors.error, '#B5474A');
  assert.equal(tokens.colors.info, '#356B91');
  assert.equal(tokens.colors.clinicalCategory, '#6E61A8');
});

test('all text-on-surface combinations satisfy WCAG AA >= 4.5:1 contrast', () => {
  const pairings = [
    [tokens.colors.textPrimary, tokens.colors.background],
    [tokens.colors.textPrimary, tokens.colors.surface],
    [tokens.colors.textPrimary, tokens.colors.surfaceSecondary],
    [tokens.colors.textSecondary, tokens.colors.background],
    [tokens.colors.textSecondary, tokens.colors.surface],
    [tokens.colors.primary, tokens.colors.surface],
    [tokens.colors.primary, tokens.colors.surfaceSecondary],
    [tokens.colors.primaryForeground, tokens.colors.primary],
    [tokens.colors.accent, tokens.colors.surface],
    [tokens.colors.accent, tokens.colors.surfaceSoftTeal],
    [tokens.colors.accentForeground, tokens.colors.accent],
    [tokens.colors.success, tokens.colors.successPale],
    [tokens.colors.warning, tokens.colors.warningPale],
    [tokens.colors.error, tokens.colors.errorPale],
    [tokens.colors.errorForeground, tokens.colors.error],
    [tokens.colors.info, tokens.colors.infoPale],
    [tokens.colors.clinicalCategory, tokens.colors.clinicalCategoryPale],
  ];

  for (const [fg, bg] of pairings) {
    assert.ok(
      contrastRatio(fg, bg) >= 4.5,
      `Expected contrast ratio >= 4.5 for ${fg} on ${bg}, got ${contrastRatio(fg, bg).toFixed(2)}`
    );
  }
});

test('backward-compatible aliases remain exported without breaking legacy callers', () => {
  const requiredLegacyColorKeys = [
    'primary',
    'primaryDeep',
    'primaryPale',
    'primaryBorder',
    'teal',
    'tealDeep',
    'tealPale',
    'tealBorder',
    'bg',
    'bgSubtle',
    'surface',
    'surfaceMuted',
    'ink',
    'inkSecondary',
    'inkMuted',
    'inkSubtle',
    'inkInverse',
    'divider',
    'dividerStrong',
    'border',
    'success',
    'successPale',
    'successBorder',
    'warning',
    'warningPale',
    'warningBorder',
    'danger',
    'dangerPale',
    'dangerBorder',
    'info',
    'infoPale',
    'infoBorder',
    'muted',
    'slate50',
    'slate100',
    'slate300',
  ];

  for (const key of requiredLegacyColorKeys) {
    assert.ok(typeof tokens.color[key] === 'string' && tokens.color[key].startsWith('#'), `Missing color.${key}`);
  }
  assert.equal(tokens.round, tokens.radius);
  assert.equal(tokens.spacing, tokens.space);
});

test('complete semantic typography, layout, radius, borders, motion, and zIndex categories exist', () => {
  const expectedTypographyPresets = [
    'display',
    'pageTitle',
    'sectionTitle',
    'cardTitle',
    'body',
    'bodySecondary',
    'caption',
    'label',
    'button',
    'buttonCompact',
    'numericData',
    'clinicalData',
  ];
  for (const preset of expectedTypographyPresets) {
    assert.ok(tokens.typographyStyles[preset], `Missing typographyStyles.${preset}`);
    assert.ok(tokens.typographyStyles[preset].fontFamily.includes('Inter'));
    assert.ok(tokens.typographyStyles[preset].lineHeight >= tokens.typographyStyles[preset].fontSize);
  }

  // Radius tokens cover cards, buttons, inputs, sheets, dialogs, badges
  for (const k of ['card', 'button', 'input', 'sheet', 'dialog', 'badge']) {
    assert.equal(typeof tokens.radius[k], 'number');
  }

  // Motion durations comply with specification ranges
  assert.ok(tokens.motion.duration.fast >= 120 && tokens.motion.duration.fast <= 140);
  assert.ok(tokens.motion.duration.standard >= 180 && tokens.motion.duration.standard <= 220);
  assert.ok(tokens.motion.duration.expand >= 180 && tokens.motion.duration.expand <= 240);
  assert.ok(tokens.motion.duration.chart >= 450 && tokens.motion.duration.chart <= 650);

  // Reduced-motion support helper returns 0 when enabled
  assert.equal(tokens.motion.resolveDuration(200, false), 200);
  assert.equal(tokens.motion.resolveDuration(200, true), 0);

  // Z-index hierarchy monotonically increases
  assert.ok(tokens.zIndex.base < tokens.zIndex.elevated);
  assert.ok(tokens.zIndex.elevated < tokens.zIndex.sticky);
  assert.ok(tokens.zIndex.sticky < tokens.zIndex.modal);
  assert.ok(tokens.zIndex.modal < tokens.zIndex.toast);

  // Light theme lock
  assert.equal(tokens.theme.mode, 'light');
  assert.equal(tokens.lightTheme, tokens.theme);
});

test('Inter font asset and NaiviSense brand logo remain intact', () => {
  const assetsDir = path.join(__dirname, '..', 'assets', 'brand');
  const interPath = path.join(assetsDir, 'Inter.ttf');
  const logoPath = path.join(assetsDir, 'naivisense-logo.png');
  assert.ok(fs.existsSync(interPath), 'Inter.ttf must exist in assets/brand');
  assert.ok(fs.statSync(interPath).size > 100000, 'Inter.ttf must be non-empty variable font asset');
  assert.ok(fs.existsSync(logoPath), 'naivisense-logo.png must remain intact');
});
