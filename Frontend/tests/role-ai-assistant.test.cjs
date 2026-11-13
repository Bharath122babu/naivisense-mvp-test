const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// Load compiled contract distribution
const {
  ROLE_ASSISTANT_DEFAULTS,
  getRoleAssistantDefaults,
  validateAiMessageInput,
  AI_WORKSPACE_MAX_MESSAGE_LENGTH,
} = require('../dist-contracts/components/ai/aiSpecs.js');

test('all five roles have distinct identities, badges and tags', () => {
  const roles = ['parent', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'];
  const names = new Set();
  const badges = new Set();

  for (const role of roles) {
    const defaults = getRoleAssistantDefaults(role);
    assert.ok(defaults.name, `Role ${role} must have an assistant name`);
    assert.ok(defaults.badge, `Role ${role} must have a badge`);
    assert.ok(defaults.roleTitle, `Role ${role} must have a role title`);
    assert.ok(defaults.tagline, `Role ${role} must have a tagline`);
    assert.ok(defaults.safetyNotice, `Role ${role} must have a safety notice`);
    assert.ok(Array.isArray(defaults.starterQuestions), `Role ${role} must have starter questions`);
    assert.ok(defaults.starterQuestions.length >= 4, `Role ${role} must have at least 4 starter questions`);

    names.add(defaults.name);
    badges.add(defaults.badge);
  }

  // Verify all 5 are completely distinct
  assert.equal(names.size, 5, 'All 5 role assistants must have unique identity names');
  assert.equal(badges.size, 5, 'All 5 role assistants must have unique badges');

  // Verify specific prompt identities
  assert.equal(ROLE_ASSISTANT_DEFAULTS.parent.name, 'NaiviSense Care Assistant');
  assert.equal(ROLE_ASSISTANT_DEFAULTS.therapist.name, 'NaiviSense Therapy Copilot');
  assert.equal(ROLE_ASSISTANT_DEFAULTS.lead_therapist.name, 'NaiviSense Clinical Supervisor Copilot');
  assert.equal(ROLE_ASSISTANT_DEFAULTS.dietician.name, 'NaiviSense Nutrition Copilot');
  assert.equal(ROLE_ASSISTANT_DEFAULTS.clinical_psychologist.name, 'NaiviSense Clinical Insight Copilot');
});

test('emergency handling is strictly configured by role', () => {
  // Parent role has emergency support
  assert.equal(ROLE_ASSISTANT_DEFAULTS.parent.emergencySupport, true);
  assert.equal(ROLE_ASSISTANT_DEFAULTS.parent.requiresReview, false);

  // All clinician roles require human clinical review and do not attempt emergency triage
  const clinicianRoles = ['therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'];
  for (const role of clinicianRoles) {
    assert.equal(ROLE_ASSISTANT_DEFAULTS[role].emergencySupport, false, `Role ${role} should not have emergencySupport`);
    assert.equal(ROLE_ASSISTANT_DEFAULTS[role].requiresReview, true, `Role ${role} must require clinical review`);
  }
});

test('role starter questions match Section 9 requirements', () => {
  const parentPrompts = ROLE_ASSISTANT_DEFAULTS.parent.starterQuestions.map((q) => q.prompt);
  assert.ok(parentPrompts.some((p) => p.includes('home plan')));
  assert.ok(parentPrompts.some((p) => p.includes('pending')));
  assert.ok(parentPrompts.some((p) => p.includes('assessment')));

  const therapistPrompts = ROLE_ASSISTANT_DEFAULTS.therapist.starterQuestions.map((q) => q.prompt);
  assert.ok(therapistPrompts.some((p) => p.includes('sessions')));
  assert.ok(therapistPrompts.some((p) => p.includes('session notes')));
  assert.ok(therapistPrompts.some((p) => p.includes('therapy goals')));

  const leadPrompts = ROLE_ASSISTANT_DEFAULTS.lead_therapist.starterQuestions.map((q) => q.prompt);
  assert.ok(leadPrompts.some((p) => p.includes('clinical reviews')));
  assert.ok(leadPrompts.some((p) => p.includes('open concerns')));
  assert.ok(leadPrompts.some((p) => p.includes('documentation')));

  const dietPrompts = ROLE_ASSISTANT_DEFAULTS.dietician.starterQuestions.map((q) => q.prompt);
  assert.ok(dietPrompts.some((p) => p.includes('diet plan')));
  assert.ok(dietPrompts.some((p) => p.includes('meal-plan draft')));
  assert.ok(dietPrompts.some((p) => p.includes('allergies')));

  const psychPrompts = ROLE_ASSISTANT_DEFAULTS.clinical_psychologist.starterQuestions.map((q) => q.prompt);
  assert.ok(psychPrompts.some((p) => p.includes('assessment history')));
  assert.ok(psychPrompts.some((p) => p.includes('observations')));
  assert.ok(psychPrompts.some((p) => p.includes('15 developmental domains')));
});

test('message validation enforces length and non-empty bounds', () => {
  assert.equal(validateAiMessageInput('').valid, false);
  assert.equal(validateAiMessageInput('   ').valid, false);
  assert.equal(validateAiMessageInput('Valid clinical inquiry').valid, true);

  const tooLong = 'a'.repeat(AI_WORKSPACE_MAX_MESSAGE_LENGTH + 1);
  assert.equal(validateAiMessageInput(tooLong).valid, false);
});

test('chat screen and components adhere to Step 10 production readiness', () => {
  const chatPath = path.resolve(__dirname, '../app/(app)/chat.tsx');
  const chatSrc = fs.readFileSync(chatPath, 'utf8');

  // Zero Alert.alert
  assert.ok(!chatSrc.includes('Alert.alert'), 'chat.tsx must not use native Alert.alert');

  // Zero raw router.back()
  assert.ok(!chatSrc.includes('router.back()'), 'chat.tsx must not use raw router.back()');

  // Zero stray hardcoded hex colors
  const rawHexMatches = chatSrc.match(/#[0-9a-fA-F]{3,8}/g) || [];
  assert.equal(rawHexMatches.length, 0, `chat.tsx contains stray hex colors: ${rawHexMatches.join(', ')}`);
});
