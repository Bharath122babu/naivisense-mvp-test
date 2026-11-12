const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const aiSpecs = require('../dist-contracts/components/ai/aiSpecs.js');
const nutritionSpecs = require('../dist-contracts/components/nutrition/nutritionSpecs.js');
const mediaSpecs = require('../dist-contracts/components/media/mediaSpecs.js');
const notificationSpecs = require('../dist-contracts/components/notifications/notificationSpecs.js');

const ROOT = path.join(__dirname, '..');

test('AI clinical workspace enforces RBAC, capability scoping, and clinician review routing', () => {
  assert.equal(aiSpecs.canAccessClinicalAiWorkspace('parent'), false);
  assert.equal(aiSpecs.canAccessClinicalAiWorkspace('platform_admin'), false);
  assert.equal(aiSpecs.canAccessClinicalAiWorkspace('therapist'), true);
  assert.equal(aiSpecs.canAccessClinicalAiWorkspace('clinical_psychologist'), true);
  assert.equal(aiSpecs.canAccessClinicalAiWorkspace('dietician'), true);
  assert.equal(aiSpecs.canAccessClinicalAiWorkspace('lead_therapist'), true);
  assert.equal(aiSpecs.canAccessClinicalAiWorkspace('center_head'), true);

  assert.equal(aiSpecs.canGenerateAiDrafts('clinical_psychologist'), false);
  assert.equal(aiSpecs.canGenerateAiDrafts('parent'), false);
  assert.equal(aiSpecs.canGenerateAiDrafts('dietician'), true);
  assert.equal(aiSpecs.canGenerateAiDrafts('therapist'), true);

  const dietCaps = aiSpecs.getAvailableAiCapabilities('dietician').map((c) => c.id);
  assert.deepEqual(dietCaps, ['diet_summary']);

  assert.equal(aiSpecs.resolveAiDraftApprovalRoute('therapist', 'therapy_plan', 'pending'), 'ai_draft');
  assert.equal(aiSpecs.resolveAiDraftApprovalRoute('center_head', 'home_plan', 'pending'), 'none');
  assert.equal(aiSpecs.resolveAiDraftApprovalRoute('therapist', 'home_plan', 'pending'), 'child_home_plan');
  assert.equal(aiSpecs.resolveAiDraftApprovalRoute('dietician', 'diet_plan', 'pending'), 'child_diet_plan');
  assert.equal(aiSpecs.resolveAiDraftApprovalRoute('therapist', 'therapy_plan', 'approved'), 'none');

  const sections = aiSpecs.formatAiDraftSections({
    summary: 'Calm sensory routine for afternoon transitions.',
    goals: [{ title: 'Joint attention', rationale: 'Increases engagement' }],
    safety_notes: ['Supervise marble play'],
    empty_value: null,
  });
  assert.equal(sections.length, 3);
  assert.equal(sections[0].paragraphs[0], 'Calm sensory routine for afternoon transitions.');
  assert.match(sections[1].bullets[0], /Joint attention/);

  assert.equal(aiSpecs.validateAiMessageInput('   ').valid, false);
  assert.equal(aiSpecs.validateAiMessageInput('a'.repeat(10001)).valid, false);
  assert.equal(aiSpecs.validateAiMessageInput('Summarize speech progress').valid, true);
});

test('Nutrition specs normalize meal items cleanly without fabricating macros and filter requests accurately', () => {
  const foods = nutritionSpecs.extractMealFoodItems({
    foods: ['Warm oats', { name: 'Chia cup', portion: '1/2 cup', notes: 'soaked' }, { name: '  ' }],
  });
  assert.deepEqual(foods, [
    { name: 'Warm oats' },
    { name: 'Chia cup', portion: '1/2 cup', notes: 'soaked' },
  ]);

  assert.equal(nutritionSpecs.resolveMealCaloriesDisplay(0), null);
  assert.equal(nutritionSpecs.resolveMealCaloriesDisplay(245.4), '~245 kcal');

  const sorted = nutritionSpecs.sortMealsChronologically([
    { meal_id: '4', meal_time: 'dinner', name: 'Dinner' },
    { meal_id: '1', meal_time: 'breakfast', name: 'Breakfast' },
    { meal_id: '3', meal_time: 'snack', name: 'Snack' },
    { meal_id: '2', meal_time: 'lunch', name: 'Lunch' },
  ]);
  assert.deepEqual(
    sorted.map((m) => m.meal_id),
    ['1', '2', '3', '4']
  );

  const headCaps = nutritionSpecs.resolveDietRequestCapabilities('center_head', 'requested');
  assert.equal(headCaps.canCreate, true);
  assert.equal(headCaps.canAssignDietician, true);
  assert.equal(headCaps.canAdvanceToAccepted, false);

  const dietCaps = nutritionSpecs.resolveDietRequestCapabilities('dietician', 'requested');
  assert.equal(dietCaps.canAdvanceToAccepted, true);
  assert.equal(dietCaps.canAuthorPlanForRequest, true);

  const requests = [
    { _id: '1', child_id: 'c1', reason: 'Allergy substitution', status: 'requested' },
    { _id: '2', child_id: 'c2', reason: 'Iron enrichment', status: 'completed' },
  ];
  const childNames = new Map([
    ['c1', 'Aarav'],
    ['c2', 'Meera'],
  ]);
  assert.equal(nutritionSpecs.filterDietRequests(requests, 'active').length, 1);
  assert.equal(nutritionSpecs.filterDietRequests(requests, 'completed').length, 1);
  assert.equal(nutritionSpecs.filterDietRequests(requests, 'all', 'aarav', childNames).length, 1);
});

test('Media specs enforce 150 MB limit, allowed types, RBAC, and secret redaction', () => {
  assert.equal(mediaSpecs.MAX_VIDEO_UPLOAD_BYTES, 150 * 1024 * 1024);

  const tooBig = mediaSpecs.validateVideoUploadSelection({
    name: 'session.mp4',
    size: mediaSpecs.MAX_VIDEO_UPLOAD_BYTES + 1,
    mimeType: 'video/mp4',
  });
  assert.equal(tooBig.valid, false);
  assert.match(tooBig.error, /150 MB/);

  const badType = mediaSpecs.validateVideoUploadSelection({
    name: 'notes.pdf',
    size: 1024,
    mimeType: 'application/pdf',
  });
  assert.equal(badType.valid, false);

  const valid = mediaSpecs.validateVideoUploadSelection({
    name: 'fine_motor.mov',
    size: 4 * 1024 * 1024,
    mimeType: 'video/quicktime',
  });
  assert.equal(valid.valid, true);

  assert.equal(mediaSpecs.canUploadClinicalVideo('parent'), true);
  assert.equal(mediaSpecs.canUploadClinicalVideo('dietician'), false);
  assert.equal(mediaSpecs.canUploadClinicalVideo('platform_admin'), false);

  assert.equal(mediaSpecs.canManageVideoRecord({ uploaded_by: 'u1' }, 'u1', 'therapist'), true);
  assert.equal(mediaSpecs.canManageVideoRecord({ uploaded_by: 'u1' }, 'u2', 'therapist'), false);
  assert.equal(mediaSpecs.canManageVideoRecord({ uploaded_by: 'u1' }, 'u2', 'center_head'), true);

  const sanitized = mediaSpecs.redactMediaSecrets(
    'Failed GET https://host/media?signature=secret123&expires=999 with Bearer eyJhbGciOiJIUzI1NiJ9'
  );
  assert.equal(sanitized.includes('secret123'), false);
  assert.equal(sanitized.includes('eyJhbGciOiJIUzI1NiJ9'), false);
});

test('Notification specs match backend read:bool field, classify types, and guard deep links', () => {
  assert.equal(notificationSpecs.isNotificationRead({ read: true }), true);
  assert.equal(notificationSpecs.isNotificationRead({ read: false, is_read: true }), false);
  assert.equal(notificationSpecs.isNotificationRead({}), false);

  const sample = [
    { _id: 'n1', title: 'Alert', read: false, type: 'alert', created_at: '2026-11-10T10:00:00Z' },
    { _id: 'n2', title: 'Done', read: true, type: 'session_reminder', created_at: '2026-11-10T09:00:00Z' },
  ];
  assert.equal(notificationSpecs.countUnreadNotifications(sample), 1);
  assert.equal(notificationSpecs.filterNotifications(sample, { status: 'unread', category: 'all' }).length, 1);
  assert.equal(notificationSpecs.filterNotifications(sample, { status: 'all', category: 'sessions' }).length, 1);

  assert.deepEqual(
    notificationSpecs.resolveNotificationTarget(
      { type: 'session_reminder', data: { session_id: 'a'.repeat(24) } },
      'parent'
    ),
    {
      pathname: '/(app)/session/[id]',
      params: { id: 'a'.repeat(24) },
      actionLabel: 'Open Session',
    }
  );
  assert.deepEqual(
    notificationSpecs.resolveNotificationTarget(
      { type: 'alert', data: { child_id: 'b'.repeat(24) } },
      'therapist'
    ),
    {
      pathname: '/(app)/child/[id]',
      params: { id: 'b'.repeat(24), tab: 'observations_alerts' },
      actionLabel: 'Review Note',
    }
  );
  assert.equal(
    notificationSpecs.resolveNotificationTarget(
      { type: 'alert', data: { child_id: 'b'.repeat(24) } },
      'platform_admin'
    ),
    null
  );
  assert.equal(
    notificationSpecs.resolveNotificationTarget(
      { type: 'session', data: { session_id: '../hack' } },
      'parent'
    ),
    null
  );
});

test('all Step 08 module components and screens enforce Step 02 token, alert, and navigation hygiene', () => {
  const dirs = [
    path.join(ROOT, 'src', 'components', 'ai'),
    path.join(ROOT, 'src', 'components', 'nutrition'),
    path.join(ROOT, 'src', 'components', 'media'),
    path.join(ROOT, 'src', 'components', 'notifications'),
  ];
  const filesToScan = [
    path.join(ROOT, 'src', 'components', 'VoiceDictationButton.tsx'),
    path.join(ROOT, 'src', 'components', 'TherapistDocumentManager.tsx'),
    path.join(ROOT, 'src', 'components', 'DietPlanSection.tsx'),
    path.join(ROOT, 'src', 'components', 'EditableDietPlan.tsx'),
    path.join(ROOT, 'src', 'components', 'DietMealCheckIn.tsx'),
    path.join(ROOT, 'src', 'components', 'Shell.tsx'),
    path.join(ROOT, 'app', '(app)', 'workspace.tsx'),
    path.join(ROOT, 'app', '(app)', 'chat.tsx'),
    path.join(ROOT, 'app', '(app)', 'reference-jobs.tsx'),
    path.join(ROOT, 'app', '(app)', 'diet', 'new.tsx'),
    path.join(ROOT, 'app', '(app)', 'diet', 'requests.tsx'),
    path.join(ROOT, 'app', '(app)', 'videos.tsx'),
    path.join(ROOT, 'app', '(app)', 'video', '[id].tsx'),
    path.join(ROOT, 'app', '(app)', 'notifications.tsx'),
    path.join(ROOT, 'app', '(app)', 'members', 'new.tsx'),
    path.join(ROOT, 'app', '(app)', 'centre.tsx'),
    ...dirs.flatMap((d) =>
      fs
        .readdirSync(d)
        .filter((f) => /\.(ts|tsx)$/.test(f))
        .map((f) => path.join(d, f))
    ),
  ];

  for (const file of filesToScan) {
    const src = fs.readFileSync(file, 'utf8');
    const rel = path.relative(ROOT, file);
    assert.equal(/#[0-9A-Fa-f]{3,8}\b/.test(src), false, `Hardcoded hex found in ${rel}`);
    assert.equal(/rgba?\(/i.test(src), false, `Hardcoded rgb/rgba found in ${rel}`);
    assert.equal(
      /fontWeight\s*:\s*['"](?:400|500|600|700)['"]/.test(src),
      false,
      `Raw fontWeight literal found in ${rel}`
    );
    assert.equal(/Alert\.alert/.test(src), false, `Alert.alert must not appear in ${rel}`);
    assert.equal(/router\.back\s*\(/.test(src), false, `router.back() must use useSafeBack in ${rel}`);
  }

  const shellSrc = fs.readFileSync(path.join(ROOT, 'src', 'components', 'Shell.tsx'), 'utf8');
  assert.ok(shellSrc.includes('countUnreadNotifications'));

  const childRouteSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', 'child', '[id].tsx'), 'utf8');
  assert.ok(childRouteSrc.includes('requestedTab'));

  const notifSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', 'notifications.tsx'), 'utf8');
  assert.equal(
    /push.?notification|notification.?preferences|email.?toggle/i.test(notifSrc),
    false,
    'Do not fabricate notification preferences controls that have no backend API'
  );
});
