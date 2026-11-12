const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const helpers = require('../dist-contracts/components/child/helpers.js');

const ROOT = path.join(__dirname, '..');

test('isValidObjectId validates 24-char Mongo/BSON hex strings and rejects malformed IDs', () => {
  assert.equal(helpers.isValidObjectId('650000000000000000000001'), true);
  assert.equal(helpers.isValidObjectId('ABCDEF1234567890abcdef12'), true);
  assert.equal(helpers.isValidObjectId(''), false);
  assert.equal(helpers.isValidObjectId(null), false);
  assert.equal(helpers.isValidObjectId(undefined), false);
  assert.equal(helpers.isValidObjectId('65000000000000000000000'), false);
  assert.equal(helpers.isValidObjectId('65000000000000000000000g'), false);
  assert.equal(helpers.isValidObjectId('../admin'), false);
});

test('getChildProfileCapabilities enforces exact FastAPI RBAC & tab visibility across all 7 roles', () => {
  const admin = helpers.getChildProfileCapabilities('platform_admin');
  assert.equal(admin.canAccessChildProfile, false);
  assert.equal(admin.tabs.length, 0);
  assert.equal(admin.canEditChildIntake, false);
  assert.equal(admin.canViewClinicalIntake, false);

  const anon = helpers.getChildProfileCapabilities(undefined);
  assert.equal(anon.canAccessChildProfile, false);
  assert.equal(anon.tabs.length, 0);

  const parent = helpers.getChildProfileCapabilities('parent');
  assert.equal(parent.canAccessChildProfile, true);
  assert.equal(parent.tabs.length, 10);
  assert.deepEqual(
    parent.tabs.slice(0, 5).map((t) => t.id),
    ['overview', 'today', 'progress', 'home_plan', 'diet']
  );
  assert.equal(parent.tabs.find((t) => t.id === 'observations_alerts')?.label, 'Notes & Alerts');
  assert.equal(parent.tabs.find((t) => t.id === 'media')?.label, 'Videos');
  assert.equal(parent.canLogHomeTasks, true);
  assert.equal(parent.canLogMeals, true);
  assert.equal(parent.canCreateConcern, true);
  assert.equal(parent.canCreateAlert, true);
  assert.equal(parent.canUploadVideo, true);
  for (const forbiddenFlag of [
    'canEditChildIntake',
    'canOpenAdminReport',
    'canScheduleSession',
    'canCreateAssessment',
    'canViewPendingHomeDraft',
    'canManageHomePlan',
    'canViewPendingDietDraft',
    'canManageDietPlan',
    'canRequestDietician',
    'canViewDietRequests',
    'canAdvanceDietRequest',
    'canAssignDietician',
    'canManageGoals',
    'canViewDraftGoals',
    'canViewDraftReviews',
    'canManageReviews',
    'canViewAdminNotes',
    'canResolveConcern',
    'canResolveAlert',
    'canViewClinicalIntake',
    'canViewDocuments',
    'canViewPrivateSessionNotes',
  ]) {
    assert.equal(parent[forbiddenFlag], false, `parent must NOT have ${forbiddenFlag}`);
  }

  const therapist = helpers.getChildProfileCapabilities('therapist');
  assert.equal(therapist.canAccessChildProfile, true);
  assert.equal(therapist.tabs.length, 9);
  assert.equal(therapist.tabs.some((t) => t.id === 'today'), false);
  assert.equal(therapist.canCreateAssessment, true);
  assert.equal(therapist.canScheduleSession, true);
  assert.equal(therapist.canManageHomePlan, true);
  assert.equal(therapist.canManageDietPlan, true);
  assert.equal(therapist.canRequestDietician, true);
  assert.equal(therapist.canViewDietRequests, true);
  assert.equal(therapist.canManageGoals, true);
  assert.equal(therapist.canManageReviews, true);
  assert.equal(therapist.canResolveConcern, true);
  assert.equal(therapist.canCreateAlert, true);
  assert.equal(therapist.canResolveAlert, true);
  assert.equal(therapist.canAssignDietician, false);
  assert.equal(therapist.canAdvanceDietRequest, false);
  assert.equal(therapist.canEditChildIntake, false);
  assert.equal(therapist.canOpenAdminReport, false);

  const lead = helpers.getChildProfileCapabilities('lead_therapist');
  assert.equal(lead.tabs.length, 9);
  assert.equal(lead.canManageHomePlan, true);
  assert.equal(lead.canManageGoals, true);
  assert.equal(lead.canManageReviews, true);
  assert.equal(lead.canResolveConcern, true);
  assert.equal(lead.canResolveAlert, true);
  assert.equal(lead.canViewPendingHomeDraft, true);
  assert.equal(lead.canViewPendingDietDraft, true);
  assert.equal(lead.canViewDietRequests, true);
  assert.equal(lead.canManageDietPlan, false);
  assert.equal(lead.canScheduleSession, false);
  assert.equal(lead.canCreateAssessment, false);
  assert.equal(lead.canCreateAlert, false);

  const head = helpers.getChildProfileCapabilities('center_head');
  assert.equal(head.tabs.length, 9);
  assert.equal(head.canEditChildIntake, true);
  assert.equal(head.canOpenAdminReport, true);
  assert.equal(head.canScheduleSession, true);
  assert.equal(head.canRequestDietician, true);
  assert.equal(head.canViewDietRequests, true);
  assert.equal(head.canAssignDietician, true);
  assert.equal(head.canAdvanceDietRequest, true);
  assert.equal(head.canManageGoals, true);
  assert.equal(head.canManageReviews, true);
  assert.equal(head.canResolveConcern, true);
  assert.equal(head.canResolveAlert, true);
  assert.equal(head.canManageHomePlan, false);
  assert.equal(head.canManageDietPlan, false);
  assert.equal(head.canCreateAlert, false);

  const dietician = helpers.getChildProfileCapabilities('dietician');
  assert.equal(dietician.tabs.length, 9);
  assert.equal(dietician.tabs[1].id, 'diet', 'dietician workspace elevates Nutrition & Diet right after Overview');
  assert.equal(dietician.canManageDietPlan, true);
  assert.equal(dietician.canAdvanceDietRequest, true);
  assert.equal(dietician.canViewDietRequests, true);
  assert.equal(dietician.canViewPendingDietDraft, true);
  assert.equal(dietician.canViewClinicalIntake, true);
  assert.equal(dietician.canCreateAlert, false);
  assert.equal(dietician.canCreateConcern, false);
  assert.equal(dietician.canManageHomePlan, false);
  assert.equal(dietician.canManageGoals, false);

  const psych = helpers.getChildProfileCapabilities('clinical_psychologist');
  assert.equal(psych.tabs.length, 9);
  assert.equal(psych.canCreateConcern, true);
  assert.equal(psych.canCreateAlert, true);
  assert.equal(psych.canUploadVideo, true);
  assert.equal(psych.canViewClinicalIntake, true);
  assert.equal(psych.canViewDocuments, true);
  assert.equal(psych.canViewPrivateSessionNotes, true);
  assert.equal(psych.canManageHomePlan, false);
  assert.equal(psych.canManageDietPlan, false);
  assert.equal(psych.canManageGoals, false);
  assert.equal(psych.canManageReviews, false);
  assert.equal(psych.canResolveConcern, false);
  assert.equal(psych.canResolveAlert, false);
});

test('weekday conventions differentiate ChildTherapist Sunday=0 from HomePlan/DietPlan Monday=0', () => {
  const routine = helpers.formatWeeklySchedule([
    { enrollment_mode: 'online', days: [0, 3], from_time: '09:30:00', to_time: '10:15' },
  ]);
  assert.deepEqual(routine, [
    { modeLabel: 'Online', daysLabel: 'Sun, Wed', timeRange: '09:30 – 10:15' },
  ]);

  assert.equal(helpers.formatPlanRecurrence('daily', [0, 1]), 'Daily');
  assert.equal(helpers.formatPlanRecurrence('weekly', [0, 2, 4]), 'Weekly · Mon, Wed, Fri');
  assert.equal(helpers.formatPlanRecurrence('weekly', []), 'Weekly (flexible days)');
});

test('guideline normalizers, meal sorters, and task time-of-day buckets handle mixed backend formats', () => {
  assert.deepEqual(helpers.normalizeGuidelineEntry('Keep sessions under 20 mins'), {
    description: 'Keep sessions under 20 mins',
  });
  assert.deepEqual(
    helpers.normalizeGuidelineEntry({
      category: 'safety',
      title: 'Choking precaution',
      description: 'Quarter soft fruits before serving',
    }),
    {
      category: 'safety',
      title: 'Choking precaution',
      description: 'Quarter soft fruits before serving',
    }
  );
  assert.equal(helpers.normalizeGuidelineEntry('   '), null);

  assert.deepEqual(helpers.normalizeMealFood('Warm oats'), { name: 'Warm oats' });
  assert.deepEqual(
    helpers.normalizeMealFood({ name: 'Moong chilla', portion: '1 medium', notes: 'soft texture' }),
    { name: 'Moong chilla', portion: '1 medium', notes: 'soft texture' }
  );

  const sortedMeals = helpers.sortMealsByTime([
    { meal_id: 'm4', meal_time: 'dinner', name: 'Dinner' },
    { meal_id: 'm1', meal_time: 'breakfast', name: 'Breakfast' },
    { meal_id: 'm3', meal_time: 'snack', name: 'Snack' },
    { meal_id: 'm2', meal_time: 'lunch', name: 'Lunch' },
  ]);
  assert.deepEqual(
    sortedMeals.map((m) => m.meal_id),
    ['m1', 'm2', 'm3', 'm4']
  );

  const groupedTasks = helpers.groupTasksByTimeOfDay([
    { task_id: 't3', time_of_day: 'evening', title: 'Story wind-down' },
    { task_id: 't1', time_of_day: 'morning', title: 'Joint attention' },
    { task_id: 't2', time_of_day: 'afternoon', title: 'Fine motor pegboard' },
  ]);
  assert.deepEqual(
    groupedTasks.map((g) => [g.timeOfDay, g.tasks[0].task_id]),
    [
      ['morning', 't1'],
      ['afternoon', 't2'],
      ['evening', 't3'],
    ]
  );
});

test('extractSessionScorePoints hides unpublished notes from parents without fabricating scores', () => {
  const sessions = [
    {
      _id: 's1',
      status: 'completed',
      scheduled_at_utc: '2026-11-01T10:00:00Z',
      center_scheduled_at: '2026-11-01T15:30:00+05:30',
      notes_published: true,
      notes: {
        attention_score: 6,
        communication_score: 7,
        motor_score: 8,
        behavior_score: 7,
        mood: 'engaged',
      },
    },
    {
      _id: 's2',
      status: 'completed',
      scheduled_at_utc: '2026-11-05T10:00:00Z',
      center_scheduled_at: '2026-11-05T15:30:00+05:30',
      notes_published: false,
      notes: {
        attention_score: 9,
        communication_score: 9,
        motor_score: 9,
        behavior_score: 9,
      },
    },
    {
      _id: 's3',
      status: 'scheduled',
      scheduled_at_utc: '2026-11-12T10:00:00Z',
    },
  ];

  const parentPoints = helpers.extractSessionScorePoints(sessions, 'parent');
  assert.equal(parentPoints.length, 1);
  assert.equal(parentPoints[0].sessionId, 's1');
  assert.equal(parentPoints[0].overall, 7);

  const clinicianPoints = helpers.extractSessionScorePoints(sessions, 'therapist');
  assert.equal(clinicianPoints.length, 2);
  assert.equal(clinicianPoints[1].sessionId, 's2');
  assert.equal(clinicianPoints[1].overall, 9);
});

test('summarizeAssessmentComparison compares 15 domains cleanly without fake zeros', () => {
  const comparison = helpers.summarizeAssessmentComparison([
    {
      _id: 'a2',
      date: '2026-11-10T00:00:00Z',
      overall_score_pct: 72,
      risk_level: 'green',
      is_complete: true,
      domain_scores: { attention: 80, sensory: 64 },
    },
    {
      _id: 'a1',
      date: '2026-10-10T00:00:00Z',
      overall_score_pct: 58,
      risk_level: 'amber',
      is_complete: true,
      domain_scores: { attention: 65, sensory: 50 },
    },
  ]);

  assert.equal(comparison.latestScore, 72);
  assert.equal(comparison.previousScore, 58);
  assert.equal(comparison.overallDelta, 14);
  assert.equal(comparison.domainRows.length, 15);
  const attentionRow = comparison.domainRows.find((d) => d.key === 'attention');
  assert.deepEqual(attentionRow, {
    key: 'attention',
    title: 'Attention & Executive Function',
    type: 'standard',
    latestPct: 80,
    previousPct: 65,
    delta: 15,
  });
  const unmeasuredRow = comparison.domainRows.find((d) => d.key === 'gross_motor');
  assert.equal(unmeasuredRow.latestPct, null);
  assert.equal(unmeasuredRow.delta, null);
});

test('summarizeClinicalIntake redacts clinical intake for parents and elevates nutrition for dieticians', () => {
  const sampleChild = {
    _id: '650000000000000000000001',
    name: 'Aarav',
    nutrition_profile: { diet_type: 'Vegetarian', allergies: ['Peanuts'] },
    medical: { birth_history: 'Full term' },
    functional_baseline: { communication_level: 'Single words' },
    emergency_contact: { name: 'Riya', phone: '+919999999999' },
  };

  assert.deepEqual(helpers.summarizeClinicalIntake(sampleChild, 'parent'), []);
  assert.deepEqual(helpers.summarizeClinicalIntake(sampleChild, 'platform_admin'), []);

  const dieticianSections = helpers.summarizeClinicalIntake(sampleChild, 'dietician');
  assert.equal(dieticianSections[0].key, 'nutrition_profile');
  assert.ok(dieticianSections.some((s) => s.key === 'medical'));

  const therapistSections = helpers.summarizeClinicalIntake(sampleChild, 'therapist');
  assert.ok(therapistSections.length >= 4);
});

test('summarizeChildOverview hides draft reviews and strips admin_notes for parents', () => {
  const reviewDraft = {
    _id: 'r2',
    child_id: 'c1',
    review_type: 'monthly',
    text_observations: 'Draft internal review',
    admin_notes: 'Confidential staff note',
    status: 'draft',
  };
  const reviewPublished = {
    _id: 'r1',
    child_id: 'c1',
    review_type: 'monthly',
    text_observations: 'Great joint attention progress',
    admin_notes: 'Internal supervisor note',
    status: 'published',
  };

  const parentSummary = helpers.summarizeChildOverview({
    role: 'parent',
    reviews: [reviewDraft, reviewPublished],
    goals: [
      { _id: 'g1', child_id: 'c1', title: 'Draft goal', status: 'proposed' },
      { _id: 'g2', child_id: 'c1', title: 'Active goal', status: 'active' },
    ],
    alerts: [
      { _id: 'al1', child_id: 'c1', severity: 'medium', description: 'Open', status: 'open' },
      { _id: 'al2', child_id: 'c1', severity: 'low', description: 'Done', status: 'resolved' },
    ],
    concerns: [
      { _id: 'cn1', child_id: 'c1', category: 'sensory', description: 'Noise sensitivity', status: 'in_progress' },
    ],
  });

  assert.equal(parentSummary.openAlertsCount, 1);
  assert.equal(parentSummary.openConcernsCount, 1);
  assert.equal(parentSummary.latestReview._id, 'r1');
  assert.equal(parentSummary.latestReview.admin_notes, undefined);

  const staffSummary = helpers.summarizeChildOverview({
    role: 'therapist',
    reviews: [reviewDraft, reviewPublished],
  });
  assert.equal(staffSummary.latestReview._id, 'r2');
  assert.equal(staffSummary.latestReview.admin_notes, 'Confidential staff note');
});

test('all Step 05 child profile files maintain token hygiene and RBAC/navigation contracts', () => {
  const childDir = path.join(ROOT, 'src', 'components', 'child');
  const filesToScan = [
    path.join(ROOT, 'app', '(app)', 'child', '[id].tsx'),
    path.join(ROOT, 'src', 'components', 'ChildProgressTab.tsx'),
    path.join(ROOT, 'src', 'components', 'EditableHomePlan.tsx'),
    path.join(ROOT, 'src', 'components', 'HomePlanSection.tsx'),
    path.join(ROOT, 'src', 'components', 'EditableDietPlan.tsx'),
    path.join(ROOT, 'src', 'components', 'DietPlanSection.tsx'),
    path.join(ROOT, 'src', 'components', 'DietMealCheckIn.tsx'),
    ...fs
      .readdirSync(childDir)
      .filter((f) => /\.(ts|tsx)$/.test(f))
      .map((f) => path.join(childDir, f)),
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

  const routeSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', 'child', '[id].tsx'), 'utf8');
  assert.ok(routeSrc.includes('isValidObjectId(id)'));
  assert.ok(routeSrc.includes('caps.canAccessChildProfile'));
  assert.ok(routeSrc.includes("router.push('/(app)/session/new')"));
  assert.equal(
    routeSrc.includes("pathname: '/(app)/session/new'"),
    false,
    'session/new takes no childId route params'
  );

  const homeSectionSrc = fs.readFileSync(path.join(ROOT, 'src', 'components', 'HomePlanSection.tsx'), 'utf8');
  assert.equal(
    homeSectionSrc.includes("role === 'center_head'"),
    false,
    'center_head must not be granted home plan edit authority'
  );
  assert.ok(homeSectionSrc.includes('loggedTaskIds'));
  assert.ok(homeSectionSrc.includes('activePlan.updated_at'));

  const dietSectionSrc = fs.readFileSync(path.join(ROOT, 'src', 'components', 'DietPlanSection.tsx'), 'utf8');
  assert.ok(dietSectionSrc.includes("role === 'dietician' || role === 'therapist'"));
  assert.ok(dietSectionSrc.includes('loggedMealIds'));
  assert.ok(dietSectionSrc.includes('plan.updated_at'));

  const childDietTabSrc = fs.readFileSync(path.join(ROOT, 'src', 'components', 'child', 'ChildDietTab.tsx'), 'utf8');
  assert.ok(childDietTabSrc.includes('loggedMealIds'));
  assert.ok(childDietTabSrc.includes('plan.updated_at'));

  const repoSrc = fs.readFileSync(path.join(ROOT, 'src', 'data', 'repositories.ts'), 'utf8');
  assert.ok(repoSrc.includes('expected_edit_version: expectedEditVersion'));
});
