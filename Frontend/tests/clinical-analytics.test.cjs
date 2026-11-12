const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const analytics = require('../dist-contracts/components/analytics/analyticsSpecs.js');
const helpers = require('../dist-contracts/components/child/helpers.js');

const ROOT = path.join(__dirname, '..');

test('getProgressPeriodRange supports 7d, 30d, 90d, 180d (6M), and all windows cleanly', () => {
  const ref = new Date(2026, 10, 12, 10, 0);
  assert.deepEqual(helpers.getProgressPeriodRange('7d', ref), {
    from: '2026-11-05',
    to: '2026-11-12',
    label: 'Last 7 days',
  });
  assert.deepEqual(helpers.getProgressPeriodRange('180d', ref), {
    from: '2026-05-16',
    to: '2026-11-12',
    label: 'Last 6 months',
  });
  assert.deepEqual(helpers.getProgressPeriodRange('all', ref), {
    label: 'All recorded history',
  });
});

test('buildAssessmentTrajectory excludes incomplete records, filters by cadence, and flags compatibility differences', () => {
  const records = [
    {
      _id: 'a3',
      date: '2026-11-10T00:00:00Z',
      type: 'monthly',
      is_complete: false,
      overall_score_pct: 99,
      risk_level: 'green',
      domain_scores: { attention: 99 },
    },
    {
      _id: 'a2',
      date: '2026-11-05T00:00:00Z',
      type: 'monthly',
      is_complete: true,
      overall_score_pct: 74,
      risk_level: 'green',
      domain_scores: { attention: 80, sensory: 68 },
    },
    {
      _id: 'a1',
      date: '2026-10-01T00:00:00Z',
      type: 'initial',
      is_complete: true,
      overall_score_pct: 55,
      risk_level: 'amber',
      domain_scores: { attention: 60 },
    },
  ];

  const all = analytics.buildAssessmentTrajectory(records, 'all');
  assert.equal(all.completedCount, 2);
  assert.equal(all.incompleteCount, 1);
  assert.deepEqual(
    all.points.map((p) => p.assessmentId),
    ['a1', 'a2']
  );
  assert.equal(all.hasMixedTypes, true);
  assert.equal(all.hasVaryingDomainCoverage, true);
  assert.ok(all.compatibilityNote);

  const monthlyOnly = analytics.buildAssessmentTrajectory(records, 'monthly');
  assert.equal(monthlyOnly.points.length, 1);
  assert.equal(monthlyOnly.hasMixedTypes, false);
});

test('extractDomainHistory skips unmeasured null domains without zero-filling', () => {
  const records = [
    {
      _id: 'a1',
      date: '2026-10-01T00:00:00Z',
      type: 'initial',
      is_complete: true,
      domain_scores: { attention: 50, sensory: null },
    },
    {
      _id: 'a2',
      date: '2026-11-01T00:00:00Z',
      type: 'monthly',
      is_complete: true,
      domain_scores: { attention: 0, sensory: 64 },
    },
  ];

  const attentionPts = analytics.extractDomainHistory(records, 'attention');
  assert.equal(attentionPts.length, 2);
  assert.equal(attentionPts[1].scorePct, 0); // genuine 0% score preserved

  const sensoryPts = analytics.extractDomainHistory(records, 'sensory');
  assert.equal(sensoryPts.length, 1); // null omitted cleanly
  assert.equal(sensoryPts[0].scorePct, 64);
});

test('summarizeDomainItemsForRecord redacts item-level domain_data from parent and platform_admin', () => {
  const sample = {
    _id: 'a1',
    child_id: 'c1',
    domain_data: {
      attention: { eye_contact: { score: 0 } },
      behavioral: { tantrums: { present: true, intensity: 4, frequency: 'daily', triggers: 'Transitions' } },
      sensory: { auditory: { pattern: 'avoiding', severity: 3 } },
    },
  };

  assert.deepEqual(analytics.summarizeDomainItemsForRecord(sample, 'attention', 'parent'), []);
  assert.deepEqual(analytics.summarizeDomainItemsForRecord(sample, 'behavioral', 'platform_admin'), []);

  const staffAttention = analytics.summarizeDomainItemsForRecord(sample, 'attention', 'therapist');
  assert.equal(staffAttention.length, 1);
  assert.equal(staffAttention[0].summary, '0 · Not present');

  const staffBeh = analytics.summarizeDomainItemsForRecord(sample, 'behavioral', 'therapist');
  assert.equal(staffBeh.length, 1);
  assert.ok(staffBeh[0].summary.includes('Intensity 4/5'));
  assert.ok(staffBeh[0].detail.includes('Transitions'));

  const staffSensory = analytics.summarizeDomainItemsForRecord(sample, 'sensory', 'clinical_psychologist');
  assert.equal(staffSensory.length, 1);
  assert.ok(staffSensory[0].summary.includes('Avoiding'));
});

test('aggregateMonthlyProgress rolls up ISO weeks and completed assessments without inventing missing ratings', () => {
  const weeks = [
    {
      year: 2026,
      week: 44,
      label: '2026-W44',
      total: 4,
      completed: 3,
      avgOverall: 7,
      avgAttention: 7,
      avgCommunication: 6,
      avgMotor: 8,
      avgBehavior: 7,
    },
    {
      year: 2026,
      week: 45,
      label: '2026-W45',
      total: 2,
      completed: 2,
      avgOverall: null,
      avgAttention: null,
      avgCommunication: null,
      avgMotor: null,
      avgBehavior: null,
    },
  ];
  const assessments = [
    { _id: 'a1', date: '2026-10-30T10:00:00Z', overall_score_pct: 68, is_complete: true },
    { _id: 'a2', date: '2026-11-09T10:00:00Z', overall_score_pct: 74, is_complete: true },
  ];

  const months = analytics.aggregateMonthlyProgress(weeks, assessments);
  assert.equal(months.length, 2);
  assert.equal(months[0].monthKey, '2026-10');
  assert.equal(months[0].attendancePct, 75);
  assert.equal(months[0].avgOverall, 7);
  assert.equal(months[0].latestAssessmentScorePct, 68);

  assert.equal(months[1].monthKey, '2026-11');
  assert.equal(months[1].attendancePct, 100);
  assert.equal(months[1].avgOverall, null); // unrated week keeps null instead of fake 0
  assert.equal(months[1].latestAssessmentScorePct, 74);
});

test('buildClinicalTimeline enforces strict parent privacy redaction and platform_admin isolation', () => {
  const now = new Date('2026-11-12T12:00:00Z');
  const sessions = [
    {
      _id: 's_pub',
      status: 'completed',
      therapy_type: 'speech',
      scheduled_at_utc: '2026-11-10T10:00:00Z',
      notes_published: true,
      notes: { attention_score: 8, mood: 'calm', progress_log: 'Private staff observation' },
    },
    {
      _id: 's_priv',
      status: 'completed',
      therapy_type: 'ot',
      scheduled_at_utc: '2026-11-08T10:00:00Z',
      notes_published: false,
      notes: { attention_score: 4, mood: 'restless', progress_log: 'Unpublished note' },
    },
  ];
  const assessments = [
    {
      _id: 'ass1',
      date: '2026-11-11T09:00:00Z',
      type: 'monthly',
      overall_score_pct: 72,
      risk_level: 'green',
      is_complete: true,
      general_notes: 'Internal therapist note',
      domain_scores: { attention: 72 },
    },
  ];
  const goals = [
    { _id: 'g_draft', title: 'Draft goal', status: 'proposed', created_at: '2026-11-09T00:00:00Z' },
    { _id: 'g_act', title: 'Active goal', status: 'active', created_at: '2026-11-07T00:00:00Z' },
  ];
  const reviews = [
    {
      _id: 'r_draft',
      review_type: 'monthly',
      period_start: '2026-11-01',
      period_end: '2026-11-06',
      text_observations: 'Unpublished review',
      status: 'draft',
    },
  ];

  assert.deepEqual(
    analytics.buildClinicalTimeline({ role: 'platform_admin', sessions, assessments, goals, reviews, now }),
    []
  );

  const parentEntries = analytics.buildClinicalTimeline({
    role: 'parent',
    period: '30d',
    sessions,
    assessments,
    goals,
    reviews,
    now,
  });

  // Hides draft goal & draft review
  assert.equal(parentEntries.some((e) => e.id.includes('g_draft')), false);
  assert.equal(parentEntries.some((e) => e.id.includes('r_draft')), false);

  // Hides unpublished session scores/mood and private progress_log & assessment general_notes
  const privSession = parentEntries.find((e) => e.id === 'session-s_priv');
  assert.ok(privSession);
  assert.equal(privSession.badgeText, 'Completed');
  assert.equal(privSession.detail, undefined);

  const pubAss = parentEntries.find((e) => e.id === 'assessment-ass1');
  assert.ok(pubAss);
  assert.equal(pubAss.detail, undefined);

  const staffEntries = analytics.buildClinicalTimeline({
    role: 'therapist',
    period: '30d',
    sessions,
    assessments,
    goals,
    reviews,
    now,
  });
  assert.equal(staffEntries.find((e) => e.id === 'assessment-ass1')?.detail, 'Internal therapist note');
  assert.equal(staffEntries.some((e) => e.id.includes('g_draft')), true);
});

test('parseSavedAssessmentDraft validates assessment draft keys and sanitizes unknown fields', () => {
  const cid = 'a'.repeat(24);
  assert.equal(analytics.assessmentDraftKey(cid, 'monthly'), `assessment:${cid}:monthly`);
  assert.throws(() => analytics.assessmentDraftKey('bad-id', 'initial'));

  const parsed = analytics.parseSavedAssessmentDraft({
    version: 1,
    page: 3,
    type: 'monthly',
    notes: 'Observed cooperation',
    answers: {
      attention: {
        eye_contact: { score: 2, injected: 'bad' },
        unknown_item: { score: 3 },
      },
      unknown_domain: { foo: { score: 1 } },
    },
  });

  assert.equal(parsed.page, 3);
  assert.equal(parsed.type, 'monthly');
  assert.deepEqual(parsed.answers.attention.eye_contact, { score: 2 });
  assert.equal(parsed.answers.attention.unknown_item, undefined);
  assert.equal(parsed.answers.unknown_domain, undefined);
});

test('all Step 07 analytics components and screens uphold design token and navigation hygiene', () => {
  const analyticsDir = path.join(ROOT, 'src', 'components', 'analytics');
  const filesToScan = [
    path.join(ROOT, 'app', '(app)', 'assessment', 'new.tsx'),
    path.join(ROOT, 'app', '(app)', 'assessment', '[id].tsx'),
    path.join(ROOT, 'app', '(app)', 'report', '[id].tsx'),
    path.join(ROOT, 'app', '(app)', 'admin-child', '[id].tsx'),
    path.join(ROOT, 'src', 'components', 'ChildProgressTab.tsx'),
    path.join(ROOT, 'src', 'components', 'child', 'ChildAssessmentsTab.tsx'),
    ...fs
      .readdirSync(analyticsDir)
      .filter((f) => /\.(ts|tsx)$/.test(f))
      .map((f) => path.join(analyticsDir, f)),
  ];

  for (const file of filesToScan) {
    const src = fs.readFileSync(file, 'utf8');
    const rel = path.relative(ROOT, file);
    assert.equal(/#[0-9A-Fa-f]{3,8}\b/.test(src), false, `Hardcoded hex found in ${rel}`);
    assert.equal(/rgba?\(/i.test(src), false, `Hardcoded rgb/rgba found in ${rel}`);
    assert.equal(
      /fontWeight\s*:\s*['"](?:400|500|600|700|800)['"]/.test(src),
      false,
      `Raw fontWeight literal found in ${rel}`
    );
    assert.equal(/Alert\.alert/.test(src), false, `Alert.alert must not appear in ${rel}`);
    assert.equal(/router\.back\s*\(/.test(src), false, `router.back() must use useSafeBack in ${rel}`);
  }
});
