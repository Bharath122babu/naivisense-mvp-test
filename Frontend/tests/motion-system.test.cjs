const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const tokens = require('../dist-contracts/theme/tokens.js');
const motionSpecs = require('../dist-contracts/motion/specs.js');

const FRONTEND_ROOT = path.join(__dirname, '..');

function walkTsx(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) return walkTsx(full);
    return entry.name.endsWith('.tsx') || entry.name.endsWith('.ts') ? [full] : [];
  });
}

test('motion design tokens cover restrained clinical durations and sub-specs', () => {
  const { duration, button, card, screen, nav, modal, accordion, loading, chart } = tokens.motion;

  assert.equal(duration.instant, 0);
  assert.ok(duration.micro >= 100 && duration.micro <= 140);
  assert.ok(duration.fast >= 120 && duration.fast <= 140);
  assert.ok(duration.nav >= 140 && duration.nav <= 180);
  assert.ok(duration.standard >= 180 && duration.standard <= 220);
  assert.ok(duration.expand >= 180 && duration.expand <= 240);
  assert.ok(duration.feedback >= 180 && duration.feedback <= 260);
  assert.ok(duration.chart >= 450 && duration.chart <= 650);
  assert.ok(duration.shimmer >= 1000 && duration.shimmer <= 1400);

  assert.equal(button.pressScale, 0.985);
  assert.equal(card.pressScale, 0.988);
  assert.ok(screen.translateY >= 8 && screen.translateY <= 12);
  assert.ok(nav.tabPulseScale > 1 && nav.tabPulseScale <= 1.1);
  assert.equal(modal.sheetOffsetY, 28);
  assert.equal(modal.dialogScale, 0.96);
  assert.equal(accordion.chevronDegrees, 180);
  assert.ok(loading.pulseMinOpacity >= 0.4 && loading.pulseMaxOpacity <= 0.95);
  assert.equal(chart.duration, duration.chart);
});

test('motion specs honor reduced motion, disabled state, and delta preservation without zero resets', () => {
  const normalScreen = motionSpecs.resolveScreenEntranceSpec(false);
  const reducedScreen = motionSpecs.resolveScreenEntranceSpec(true);
  assert.deepEqual(normalScreen, { duration: 200, translateY: 10, initialOpacity: 0 });
  assert.deepEqual(reducedScreen, { duration: 0, translateY: 0, initialOpacity: 1 });

  const btnPress = motionSpecs.resolvePressMotionSpec('button', false, false);
  const cardPress = motionSpecs.resolvePressMotionSpec('card', false, false);
  const disabledBtn = motionSpecs.resolvePressMotionSpec('button', true, false);
  const reducedBtn = motionSpecs.resolvePressMotionSpec('button', false, true);
  assert.equal(btnPress.animateTransform, true);
  assert.equal(btnPress.scale, 0.985);
  assert.equal(cardPress.scale, 0.988);
  assert.equal(disabledBtn.animateTransform, false);
  assert.equal(disabledBtn.scale, 1);
  assert.equal(reducedBtn.animateTransform, false);

  const progressUpdate = motionSpecs.resolveProgressTransition(42, 74, false, 550);
  assert.deepEqual(progressUpdate, { from: 42, to: 74, duration: 550, changed: true });
  const unchanged = motionSpecs.resolveProgressTransition(50, 50, false, 550);
  assert.equal(unchanged.duration, 0);
  assert.equal(unchanged.changed, false);
  const clamped = motionSpecs.resolveProgressTransition(-12, 130, true, 550);
  assert.deepEqual(clamped, { from: 0, to: 100, duration: 0, changed: true });

  const countStep = motionSpecs.resolveNumericCountTransition(12, 19, false);
  assert.deepEqual(countStep, { from: 12, to: 19, duration: 320, animate: true });
  const countReduced = motionSpecs.resolveNumericCountTransition(12, 19, true);
  assert.deepEqual(countReduced, { from: 19, to: 19, duration: 0, animate: false });
  const countNull = motionSpecs.resolveNumericCountTransition(5, null, false);
  assert.deepEqual(countNull, { from: 0, to: 0, duration: 0, animate: false });

  assert.equal(motionSpecs.resolvePulseLoopSpec(true, true, false).shouldAnimate, true);
  assert.equal(motionSpecs.resolvePulseLoopSpec(false, true, false).shouldAnimate, false);
  assert.equal(motionSpecs.resolvePulseLoopSpec(true, false, false).shouldAnimate, false);
  assert.equal(motionSpecs.resolvePulseLoopSpec(true, true, true).shouldAnimate, false);

  const phoneSheet = motionSpecs.resolveModalMotionSpec('sheet', false, false);
  const desktopSheet = motionSpecs.resolveModalMotionSpec('sheet', true, false);
  const reducedModal = motionSpecs.resolveModalMotionSpec('dialog', true, true);
  assert.equal(phoneSheet.sheetOffsetY, 28);
  assert.equal(desktopSheet.dialogScale, 0.96);
  assert.equal(reducedModal.enterDuration, 0);
  assert.equal(reducedModal.exitDuration, 0);

  assert.equal(motionSpecs.resolveStackTransitionMode('web', false), 'fade');
  assert.equal(motionSpecs.resolveStackTransitionMode('android', false), 'slide_from_right');
  assert.equal(motionSpecs.resolveStackTransitionMode('ios', true), 'none');
});

test('reduced motion parity, loop cleanup, token hygiene, and Clinical Teal pull-to-refresh hold across codebase', () => {
  const themeProviderSrc = fs.readFileSync(
    path.join(FRONTEND_ROOT, 'src', 'theme', 'ThemeProvider.tsx'),
    'utf8'
  );
  assert.ok(themeProviderSrc.includes('prefers-reduced-motion: reduce)'));
  assert.ok(themeProviderSrc.includes('AccessibilityInfo'));

  const dictationSrc = fs.readFileSync(
    path.join(FRONTEND_ROOT, 'src', 'components', 'VoiceDictationButton.tsx'),
    'utf8'
  );
  assert.ok(dictationSrc.includes('useReducedMotion'));
  assert.ok(dictationSrc.includes('.stop()'));

  const uiSrc = fs.readFileSync(
    path.join(FRONTEND_ROOT, 'src', 'components', 'Ui.tsx'),
    'utf8'
  );
  assert.ok(uiSrc.includes('ExpandableSection'));
  assert.ok(uiSrc.includes('SuccessFeedback'));

  const motionFiles = walkTsx(path.join(FRONTEND_ROOT, 'src', 'motion'));
  for (const file of motionFiles) {
    const src = fs.readFileSync(file, 'utf8');
    assert.equal(/#[0-9A-Fa-f]{3,8}\b/.test(src), false, `Hex colour found in ${path.basename(file)}`);
    assert.equal(/rgba?\(/i.test(src), false, `rgb/rgba found in ${path.basename(file)}`);
  }

  const refreshFiles = [
    ...walkTsx(path.join(FRONTEND_ROOT, 'app', '(app)')),
    ...walkTsx(path.join(FRONTEND_ROOT, 'src', 'components', 'dashboards')),
  ];
  for (const file of refreshFiles) {
    const src = fs.readFileSync(file, 'utf8');
    assert.equal(
      /tintColor=\{(colors|color)\.primary\}/.test(src),
      false,
      `Non-teal RefreshControl tintColor found in ${path.basename(file)}`
    );
  }
});
