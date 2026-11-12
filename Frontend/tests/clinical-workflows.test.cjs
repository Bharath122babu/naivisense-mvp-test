const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const specs = require('../dist-contracts/components/clinical/workflowSpecs.js');

const ROOT = path.join(__dirname, '..');

test('getClinicalWorkflowCapabilities enforces exact FastAPI RBAC across all 7 roles', () => {
  const anon = specs.getClinicalWorkflowCapabilities(undefined);
  for (const key of Object.keys(anon)) {
    assert.equal(anon[key], false, `anonymous user must not have ${key}`);
  }

  const admin = specs.getClinicalWorkflowCapabilities('platform_admin');
  for (const key of Object.keys(admin)) {
    assert.equal(admin[key], false, `platform_admin must not have clinical workflow ${key}`);
  }

  const parent = specs.getClinicalWorkflowCapabilities('parent');
  assert.equal(parent.canRequestSessionChange, true);
  assert.equal(parent.canSubmitSessionFeedback, true);
  assert.equal(parent.canCreateConcern, true);
  assert.equal(parent.canCreateAlert, true);
  for (const staffOnly of [
    'canScheduleSession',
    'canOverrideAvailability',
    'canViewWorkspaceGoogleSync',
    'canRetrySessionCalendar',
    'canRestoreSessionCalendar',
    'canEditScheduledSession',
    'canDocumentSessionNotes',
    'canRecordOutcome',
    'canManageFollowUp',
    'canRecordManualAttendance',
    'canDecideChangeRequest',
    'canReplySessionFeedback',
    'canResolveConcern',
    'canTriageAlert',
  ]) {
    assert.equal(parent[staffOnly], false, `parent must NOT have ${staffOnly}`);
  }

  const therapist = specs.getClinicalWorkflowCapabilities('therapist');
  assert.equal(therapist.canScheduleSession, true);
  assert.equal(therapist.canEditScheduledSession, true);
  assert.equal(therapist.canRetrySessionCalendar, true);
  assert.equal(therapist.canDocumentSessionNotes, true);
  assert.equal(therapist.canRecordOutcome, true);
  assert.equal(therapist.canManageFollowUp, true);
  assert.equal(therapist.canRecordManualAttendance, true);
  assert.equal(therapist.canDecideChangeRequest, true);
  assert.equal(therapist.canReplySessionFeedback, true);
  assert.equal(therapist.canCreateConcern, true);
  assert.equal(therapist.canResolveConcern, true);
  assert.equal(therapist.canCreateAlert, true);
  assert.equal(therapist.canTriageAlert, true);
  assert.equal(therapist.canOverrideAvailability, false);
  assert.equal(therapist.canViewWorkspaceGoogleSync, false);
  assert.equal(therapist.canRestoreSessionCalendar, false);
  assert.equal(therapist.canRequestSessionChange, false);
  assert.equal(therapist.canSubmitSessionFeedback, false);

  const lead = specs.getClinicalWorkflowCapabilities('lead_therapist');
  assert.equal(lead.canScheduleSession, false, 'lead_therapist supervises sessions without direct booking permission');
  assert.equal(lead.canEditScheduledSession, false);
  assert.equal(lead.canViewWorkspaceGoogleSync, false);
  assert.equal(lead.canDocumentSessionNotes, true);
  assert.equal(lead.canRecordOutcome, true);
  assert.equal(lead.canManageFollowUp, true);
  assert.equal(lead.canRecordManualAttendance, true);
  assert.equal(lead.canDecideChangeRequest, true);
  assert.equal(lead.canReplySessionFeedback, true);
  assert.equal(lead.canCreateConcern, true);
  assert.equal(lead.canResolveConcern, true);
  assert.equal(lead.canCreateAlert, false);
  assert.equal(lead.canTriageAlert, true);

  const head = specs.getClinicalWorkflowCapabilities('center_head');
  assert.equal(head.canScheduleSession, true);
  assert.equal(head.canOverrideAvailability, true);
  assert.equal(head.canViewWorkspaceGoogleSync, true);
  assert.equal(head.canRetrySessionCalendar, true);
  assert.equal(head.canRestoreSessionCalendar, true);
  assert.equal(head.canEditScheduledSession, true);
  assert.equal(head.canDocumentSessionNotes, true);
  assert.equal(head.canRecordOutcome, true);
  assert.equal(head.canManageFollowUp, true);
  assert.equal(head.canCreateConcern, true);
  assert.equal(head.canResolveConcern, true);
  assert.equal(head.canCreateAlert, false, 'center_head triages alerts rather than creating them');
  assert.equal(head.canTriageAlert, true);

  const psych = specs.getClinicalWorkflowCapabilities('clinical_psychologist');
  assert.equal(psych.canCreateConcern, true);
  assert.equal(psych.canCreateAlert, true);
  assert.equal(psych.canScheduleSession, false);
  assert.equal(psych.canResolveConcern, false);
  assert.equal(psych.canTriageAlert, false);

  const dietician = specs.getClinicalWorkflowCapabilities('dietician');
  for (const key of Object.keys(dietician)) {
    assert.equal(dietician[key], false, `dietician uses nutrition workflows, not ${key}`);
  }
});

test('pure UTC date validation and centre-timezone week strip helpers work without device TZ drift', () => {
  assert.equal(specs.isValidIsoDateKey('2026-11-12'), true);
  assert.equal(specs.isValidIsoDateKey('2026-02-29'), false);
  assert.equal(specs.isValidIsoDateKey('2024-02-29'), true);
  assert.equal(specs.isValidIsoDateKey('2026-13-01'), false);

  assert.equal(specs.isValidTimeHHMM('09:30'), true);
  assert.equal(specs.isValidTimeHHMM('23:59'), true);
  assert.equal(specs.isValidTimeHHMM('24:00'), false);
  assert.equal(specs.isValidTimeHHMM('9:30'), false);

  assert.equal(specs.isValidCentreDateTime('2026-11-12T14:30'), true);
  assert.equal(specs.isValidCentreDateTime('2026-02-30T14:30'), false);

  assert.equal(specs.shiftDateKey('2026-11-12', 1), '2026-11-13');
  assert.equal(specs.shiftDateKey('2026-11-12', -7), '2026-11-05');
  assert.equal(specs.formatDateKeyHeader('2026-11-12'), 'Thu, Nov 12');
  assert.equal(specs.formatMonthYearFromKey('2026-11-12'), 'Nov 2026');

  const strip = specs.buildWeekDaysStrip('2026-11-12', '2026-11-12');
  assert.equal(strip.length, 7);
  assert.equal(strip[0].key, '2026-11-08');
  assert.equal(strip[0].dayName, 'Sun');
  assert.equal(strip[4].key, '2026-11-12');
  assert.equal(strip[4].isToday, true);
  assert.equal(strip[4].isSelected, true);
  assert.equal(strip[6].key, '2026-11-14');

  const s1 = { _id: 's1', center_scheduled_at: '2026-11-12T15:00:00+05:30', status: 'scheduled' };
  const s2 = { _id: 's2', center_scheduled_at: '2026-11-12T09:30:00+05:30', status: 'scheduled' };
  assert.equal(specs.extractCentreDateKey(s1), '2026-11-12');
  assert.equal(specs.extractCentreLocalDateTime(s2), '2026-11-12T09:30');
  const sorted = specs.sortSessionsChronological([s1, s2]);
  assert.deepEqual(sorted.map((s) => s._id), ['s2', 's1']);
});

test('session status, pending documentation, and category summaries match backend lifecycle', () => {
  const centerNow = '2026-11-12T14:00:00+05:30';
  const endedNoNotes = {
    _id: 's1',
    status: 'scheduled',
    center_end_at: '2026-11-12T11:45:00+05:30',
  };
  const futureScheduled = {
    _id: 's2',
    status: 'scheduled',
    center_end_at: '2026-11-12T16:45:00+05:30',
  };
  const completedWithNotes = {
    _id: 's3',
    status: 'completed',
    center_end_at: '2026-11-12T10:45:00+05:30',
    notes: { mood: 'Calm', submitted_at: '2026-11-12T11:00:00Z' },
  };
  const completedNoNotes = {
    _id: 's4',
    status: 'completed',
    center_end_at: '2026-11-12T10:45:00+05:30',
    notes: {},
  };
  const missed = {
    _id: 's5',
    status: 'no_show',
    center_end_at: '2026-11-12T09:45:00+05:30',
  };

  assert.equal(specs.hasSessionEnded(endedNoNotes, centerNow), true);
  assert.equal(specs.hasSessionEnded(futureScheduled, centerNow), false);
  assert.equal(specs.isSessionPendingDocumentation(endedNoNotes, centerNow), true);
  assert.equal(specs.isSessionPendingDocumentation(futureScheduled, centerNow), false);
  assert.equal(specs.isSessionPendingDocumentation(completedWithNotes, centerNow), false);
  assert.equal(specs.isSessionPendingDocumentation(completedNoNotes, centerNow), true);
  assert.equal(specs.isSessionPendingDocumentation(missed, centerNow), false);

  const summary = specs.summarizeSessionCategories(
    [endedNoNotes, futureScheduled, completedWithNotes, completedNoNotes, missed],
    centerNow
  );
  assert.deepEqual(summary, {
    all: 5,
    upcoming: 2,
    pendingDocs: 2,
    completed: 2,
    missedOrCancelled: 1,
  });
});

test('feedback reply resolver handles canonical reply & legacy therapist_reply consistently', () => {
  assert.equal(
    specs.resolveFeedbackReplyText({ reply: 'Thank you for sharing!', therapist_reply: 'Old' }),
    'Thank you for sharing!'
  );
  assert.equal(
    specs.resolveFeedbackReplyText({ therapist_reply: 'Legacy reply preserved' }),
    'Legacy reply preserved'
  );
  assert.equal(specs.resolveFeedbackReplyText({ rating: 2, comment: 'Waiting' }), null);

  assert.equal(specs.isFeedbackNeedsFollowUp({ rating: 2 }), true);
  assert.equal(specs.isFeedbackNeedsFollowUp({ rating: 2, reply: 'Followed up with call' }), false);
  assert.equal(specs.isFeedbackNeedsFollowUp({ rating: 5, needs_follow_up: false }), false);
});

test('8 Flutter alert categories, valid icon names, and strict validation rules match backend AlertWrite', () => {
  assert.equal(specs.ALERT_CATEGORIES.length, 8);
  assert.deepEqual(
    specs.ALERT_CATEGORIES.map((c) => c.key),
    ['fever', 'regression', 'aggression', 'seizure', 'sleep_issue', 'injury', 'emotional_stress', 'other']
  );

  const iconNamesSrc = fs.readFileSync(path.join(ROOT, 'src', 'components', 'iconNames.ts'), 'utf8');
  for (const cat of specs.ALERT_CATEGORIES) {
    assert.ok(iconNamesSrc.includes(`'${cat.icon}'`), `Alert category icon '${cat.icon}' must exist in iconNames.ts`);
  }

  assert.equal(
    specs.validateAlertInput({
      type: 'fever',
      severity: 'high',
      priority: 'urgent',
      description: 'Short',
    }),
    'Enter at least 10 characters so the clinical team has clear context.'
  );
  assert.equal(
    specs.validateAlertInput({
      type: 'seizure',
      severity: 'critical',
      priority: 'urgent',
      description: 'Child experienced brief staring episode before morning pickup.',
    }),
    null
  );
  assert.equal(
    specs.validateAlertInput({
      type: 'fever',
      severity: 'invalid',
      priority: 'normal',
      description: 'Valid length clinical observation message.',
    }),
    'Select a valid severity level.'
  );
});

test('session score validators and booking preview messages work cleanly', () => {
  assert.equal(specs.parseOptionalScore(''), null);
  assert.equal(specs.parseOptionalScore('8'), 8);
  assert.throws(() => specs.parseOptionalScore('11'));
  assert.throws(() => specs.parseOptionalScore('7.5'));

  assert.equal(
    specs.validateAllSessionScores({
      attention_score: '8',
      communication_score: '10',
      motor_score: '',
      behavior_score: '7',
    }),
    null
  );
  assert.equal(
    specs.validateAllSessionScores({ attention_score: '12' }),
    'Attention score must be an integer from 0 to 10.'
  );

  const previewMsg = specs.buildBookingPreviewMessage({
    google_connected: true,
    mode: 'online',
    will_export: true,
    meet_expected: true,
    recipients: ['parent@example.com'],
    reason: 'ok',
  });
  assert.ok(previewMsg.includes('Google Meet link'));
  assert.ok(previewMsg.includes('parent@example.com'));

  const { populated, total } = specs.countDocumentedNoteSections(
    { mood: 'Engaged', observations: 'Great focus' },
    { attention_score: '8' },
    ['Turn Taking & Sharing']
  );
  assert.equal(populated, 4);
  assert.equal(total, 5);
});

test('all Step 06 clinical workflow files maintain token hygiene and RBAC/navigation contracts', () => {
  const step06Files = [
    path.join(ROOT, 'app', '(app)', 'sessions.tsx'),
    path.join(ROOT, 'app', '(app)', 'session', '[id].tsx'),
    path.join(ROOT, 'app', '(app)', 'session', 'new.tsx'),
    path.join(ROOT, 'app', '(app)', 'calendar.tsx'),
    path.join(ROOT, 'app', '(app)', 'reviews.tsx'),
    path.join(ROOT, 'app', '(app)', 'concerns.tsx'),
    path.join(ROOT, 'src', 'components', 'SessionActions.tsx'),
    path.join(ROOT, 'src', 'components', 'SessionEditPanel.tsx'),
    path.join(ROOT, 'src', 'components', 'SessionNotesEditor.tsx'),
    path.join(ROOT, 'src', 'components', 'GoogleCalendarCard.tsx'),
    path.join(ROOT, 'src', 'components', 'clinical', 'workflowSpecs.ts'),
    path.join(ROOT, 'src', 'components', 'clinical', 'SessionFollowUpCard.tsx'),
    path.join(ROOT, 'src', 'components', 'clinical', 'SessionCalendarStatusCard.tsx'),
    path.join(ROOT, 'src', 'components', 'child', 'ChildObservationsAlertsTab.tsx'),
  ];

  for (const file of step06Files) {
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

  const calendarSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', 'calendar.tsx'), 'utf8');
  assert.ok(calendarSrc.includes('caps.canViewWorkspaceGoogleSync'));
  assert.ok(calendarSrc.includes('buildWeekDaysStrip'));
  assert.ok(calendarSrc.includes('serverTodayKey'));

  const sessionsSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', 'sessions.tsx'), 'utf8');
  assert.ok(sessionsSrc.includes("role === 'therapist' || role === 'lead_therapist'"));
  assert.ok(sessionsSrc.includes('caps.canScheduleSession'));

  const sessionDetailSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', 'session', '[id].tsx'), 'utf8');
  assert.ok(sessionDetailSrc.includes('resolveFeedbackReplyText'));
  assert.ok(sessionDetailSrc.includes('SessionCalendarStatusCard'));
  assert.ok(sessionDetailSrc.includes('SessionFollowUpCard'));

  const reviewsSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', 'reviews.tsx'), 'utf8');
  assert.ok(reviewsSrc.includes('SessionFollowUpCard'));
  assert.ok(reviewsSrc.includes('myFeedback'));
  assert.ok(reviewsSrc.includes('feedbackSummary'));

  const alertsTabSrc = fs.readFileSync(
    path.join(ROOT, 'src', 'components', 'child', 'ChildObservationsAlertsTab.tsx'),
    'utf8'
  );
  assert.ok(alertsTabSrc.includes('ALERT_CATEGORIES'));
  assert.ok(alertsTabSrc.includes('validateAlertInput'));
});
