const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const helpers = require('../dist-contracts/components/dashboards/helpers.js');
const { firstName } = require('../dist-contracts/data/domain.js');
const { ApiError } = require('../dist-contracts/api/client.js');

const ROOT = path.join(__dirname, '..');

test('optional404 returns null for HTTP 404 only and rethrows 403/500/network errors', async () => {
  const ok = await helpers.optional404(async () => ({ title: 'Active Diet' }));
  assert.deepEqual(ok, { title: 'Active Diet' });

  const notFound = await helpers.optional404(async () => {
    throw new ApiError('NOT_FOUND', 'No active plan', 404);
  });
  assert.equal(notFound, null);

  await assert.rejects(
    helpers.optional404(async () => {
      throw new ApiError('FORBIDDEN', 'Forbidden', 403);
    }),
    (err) => err instanceof ApiError && err.status === 403
  );

  await assert.rejects(
    helpers.optional404(async () => {
      throw new Error('Network down');
    }),
    /Network down/
  );
});

test('getGreeting & isNotificationUnread handle clinical time-of-day and read/is_read schemas', () => {
  assert.equal(helpers.getGreeting(new Date(2026, 10, 12, 9, 0)), 'Good morning');
  assert.equal(helpers.getGreeting(new Date(2026, 10, 12, 14, 0)), 'Good afternoon');
  assert.equal(helpers.getGreeting(new Date(2026, 10, 12, 20, 0)), 'Good evening');

  assert.equal(helpers.isNotificationUnread({ _id: '1', read: false }), true);
  assert.equal(helpers.isNotificationUnread({ _id: '2', read: true }), false);
  assert.equal(helpers.isNotificationUnread({ _id: '3', is_read: false }), true);
  assert.equal(helpers.isNotificationUnread({ _id: '4', is_read: true }), false);
  assert.equal(helpers.isNotificationUnread({ _id: '5', read_at: '2026-11-12T08:00:00Z' }), false);
  assert.equal(helpers.isNotificationUnread({ _id: '6' }), true);
});

test('getTodayHomeTasks sorts time-of-day, respects centre UTC offset, and isolates today logs from multi-day logs', () => {
  // 2026-11-12T20:00:00Z is 2026-11-13 01:30 IST (+19800s -> Friday)
  const nowUtc = new Date('2026-11-12T20:00:00Z');
  const plan = {
    _id: 'plan1',
    child_id: 'child1',
    title: 'Sensory & Communication Home Routine',
    is_active: true,
    start_date: '2026-11-01',
    end_date: '2026-11-30',
    center_utc_offset_seconds: 19800,
    tasks: [
      {
        task_id: 't_evening',
        title: 'Calming Deep Pressure',
        time_of_day: 'evening',
        duration_min: 15,
        frequency: 'daily',
      },
      {
        task_id: 't_morning',
        title: 'Oral Motor Bubbles',
        time_of_day: 'morning',
        duration_min: 10,
        frequency: 'weekly',
        days_of_week: ['friday'],
      },
      {
        task_id: 't_skip',
        title: 'Monday Only Drill',
        time_of_day: 'afternoon',
        frequency: 'weekly',
        days_of_week: ['monday'],
      },
    ],
  };

  // Yesterday's approved log must NOT shadow today's pending log for t_morning
  const logs = [
    { _id: 'l1', home_plan_id: 'plan1', task_id: 't_morning', status: 'approved', log_date: '2026-11-12' },
    { _id: 'l2', home_plan_id: 'plan1', task_id: 't_morning', status: 'pending', log_date: '2026-11-13' },
  ];

  const summary = helpers.getTodayHomeTasks(plan, logs, nowUtc);
  assert.equal(summary.planIsCurrent, true);
  assert.equal(summary.tasks.length, 2);
  assert.equal(summary.tasks[0].taskId, 't_morning');
  assert.equal(summary.tasks[0].loggedToday, true);
  assert.equal(summary.tasks[0].logStatus, 'pending');
  assert.equal(summary.tasks[0].canUndo, true);
  assert.equal(summary.tasks[0].canComplete, false);
  assert.equal(summary.tasks[1].taskId, 't_evening');
  assert.equal(summary.tasks[1].canComplete, true);
  assert.equal(summary.doneCount, 1);
});

test('formatPaiseCurrency & parsePaymentSummary format minor units and isolate multi-currency buckets', () => {
  assert.ok(helpers.formatPaiseCurrency(150000, 'INR').includes('1,500'));
  const usd = helpers.formatPaiseCurrency(2550, 'USD');
  assert.ok(usd.includes('25.50') && usd.includes('$'));

  const parsed = helpers.parsePaymentSummary({
    currency: 'INR',
    total_paid_paise: 500000,
    total_pending_paise: 120000,
    total_refunded_paise: 0,
    pending_payments: 3,
    count: 10,
    totals_by_currency: {
      INR: { currency: 'INR', total_paid_paise: 500000, total_pending_paise: 120000, total_refunded_paise: 0, count: 10, pending_payments: 3 },
      USD: { currency: 'USD', total_paid_paise: 20000, total_pending_paise: 5000, total_refunded_paise: 0, count: 2, pending_payments: 1 },
    },
  });
  assert.equal(parsed.currency, 'INR');
  assert.equal(parsed.pendingCount, 3);
  assert.equal(parsed.extraCurrencies.length, 1);
  assert.equal(parsed.extraCurrencies[0].currency, 'USD');
  assert.equal(parsed.extraCurrencies[0].pendingCount, 1);
});

test('formatSessionWallClock preserves centre_scheduled_at wall clock without handset timezone skew', () => {
  const formatted = helpers.formatSessionWallClock({
    _id: 's1',
    child_id: 'c1',
    center_scheduled_at: '2026-11-12T16:30:00',
    center_timezone: 'Asia/Kolkata',
  });
  assert.equal(formatted.timeLabel, '4:30 PM');
  assert.equal(formatted.dateLabel, '12 Nov 2026');
  assert.equal(formatted.timezoneLabel, 'Asia/Kolkata');

  const utcFallback = helpers.formatSessionWallClock({
    _id: 's2',
    child_id: 'c1',
    scheduled_at_utc: '2026-11-12T11:00:00Z',
    center_timezone: 'Asia/Kolkata',
  });
  assert.ok(utcFallback.timeLabel.includes('4:30'));
});

test('resolveMetricGridCols, chunkArray, aggregateLeadTherapistTeam, partitionDietRequests, summarizeCentres, summarizeDietStatus, extractLatestAssessment', () => {
  assert.equal(helpers.resolveMetricGridCols(320, 4), 1);
  assert.equal(helpers.resolveMetricGridCols(375, 4), 2);
  assert.equal(helpers.resolveMetricGridCols(768, 4), 4);
  assert.equal(helpers.resolveMetricGridCols(1024, 3), 3);
  assert.deepEqual(helpers.chunkArray([1, 2, 3, 4], 2), [
    [1, 2],
    [3, 4],
  ]);

  const team = helpers.aggregateLeadTherapistTeam([
    {
      _id: 'c1',
      name: 'Aarav',
      therapists: [
        { therapist_id: 't1', therapist_name: 'Priya Patel', therapy_type: 'speech' },
        { therapist_id: 't2', therapist_name: 'Karan Mehta', therapy_type: 'occupational' },
      ],
    },
    {
      _id: 'c2',
      name: 'Diya',
      therapists: [{ therapist_id: 't1', therapist_name: 'Priya Patel', therapy_type: 'sensory' }],
    },
  ]);
  assert.equal(team.length, 2);
  const priya = team.find((m) => m.therapistId === 't1');
  assert.equal(priya.assignedChildren.length, 2);
  assert.deepEqual(priya.therapyTypes, ['speech', 'sensory']);

  const diet = helpers.partitionDietRequests([
    { _id: 'd1', status: 'requested' },
    { _id: 'd2', status: 'accepted' },
    { _id: 'd3', status: 'in_progress' },
    { _id: 'd4', status: 'completed' },
    { _id: 'd5', status: 'rejected' },
  ]);
  assert.equal(diet.urgentNew.length, 1);
  assert.equal(diet.inProgress.length, 2);
  assert.equal(diet.completed.length, 2);
  assert.equal(diet.activeCount, 3);

  const centres = helpers.summarizeCentres([
    { status: 'active' },
    { status: 'active' },
    { status: 'pending' },
    { status: 'suspended' },
    { status: 'rejected' },
  ]);
  assert.deepEqual(centres, { total: 5, active: 2, pending: 1, suspended: 1, rejected: 1 });

  assert.equal(
    helpers.summarizeDietStatus(null, { status: 'pending' }).status,
    'pending_draft'
  );
  assert.equal(
    helpers.summarizeDietStatus({ _id: 'dp1', child_id: 'c1', title: 'Balanced Plan', meals: [{}, {}] }, null).mealCount,
    2
  );
  assert.equal(
    helpers.extractLatestAssessment([{ _id: 'a1', type: 'quarterly', overall_score_pct: 78.4, risk_level: 'green', date: '2026-11-10T00:00:00Z' }]).overallScorePct,
    78
  );
});

test('all dashboard modules enforce tokenized colors (zero hardcoded hex/rgba)', () => {
  const filesToScan = [
    path.join(ROOT, 'app', '(app)', 'index.tsx'),
    path.join(ROOT, 'src', 'components', 'DomainCard.tsx'),
    ...fs.readdirSync(path.join(ROOT, 'src', 'components', 'dashboard')).map((f) =>
      path.join(ROOT, 'src', 'components', 'dashboard', f)
    ),
    ...fs.readdirSync(path.join(ROOT, 'src', 'components', 'dashboards')).map((f) =>
      path.join(ROOT, 'src', 'components', 'dashboards', f)
    ),
  ].filter((p) => /\.(ts|tsx)$/.test(p));

  for (const file of filesToScan) {
    const src = fs.readFileSync(file, 'utf8');
    assert.equal(
      /#[0-9A-Fa-f]{3,8}\b/.test(src),
      false,
      `Hardcoded hex color found in ${path.relative(ROOT, file)}`
    );
    assert.equal(
      /rgba?\(/i.test(src),
      false,
      `Hardcoded rgb/rgba color found in ${path.relative(ROOT, file)}`
    );
  }
});

test('all 7 role dashboards respect backend RBAC endpoints and valid Expo Router destinations', () => {
  const dashboardsDir = path.join(ROOT, 'src', 'components', 'dashboards');
  const read = (name) => fs.readFileSync(path.join(dashboardsDir, name), 'utf8');

  const platformAdmin = read('PlatformAdminDashboard.tsx');
  for (const forbidden of [
    'referenceJobs',
    '/rag/jobs',
    'reference-jobs',
    'children.list',
    'sessions.upcoming',
    'utility.payments',
    'videos.list',
    'concerns.list',
    'utility.verification',
    'users.therapists',
    'users.staff',
  ]) {
    assert.equal(platformAdmin.includes(forbidden), false, `PlatformAdminDashboard must not reference ${forbidden}`);
  }

  const clinicalPsych = read('ClinicalPsychologistDashboard.tsx');
  for (const forbidden of ['sessions.followups', '/session-follow-ups', 'assessment/new']) {
    assert.equal(clinicalPsych.includes(forbidden), false, `ClinicalPsychologistDashboard must not reference ${forbidden}`);
  }

  const leadTherapist = read('LeadTherapistDashboard.tsx');
  for (const forbidden of ['users.therapists', 'users.staff', 'sessions.today', 'paymentsSummary']) {
    assert.equal(leadTherapist.includes(forbidden), false, `LeadTherapistDashboard must not reference ${forbidden}`);
  }

  const centerHead = read('CenterHeadDashboard.tsx');
  assert.ok(centerHead.includes('/(app)/join-requests'), 'CenterHeadDashboard must link to /(app)/join-requests');
  assert.ok(centerHead.includes('requested_role'), 'CenterHeadDashboard must read requested_role');
  assert.ok(centerHead.includes('/(app)/centre'), 'CenterHeadDashboard must link to /(app)/centre');
  assert.equal(centerHead.includes('/(app)/settings'), false, 'CenterHeadDashboard must not link to missing /(app)/settings');
  assert.equal(centerHead.includes('/(app)/members'), false, 'CenterHeadDashboard must not route join requests to /(app)/members');

  const dietician = read('DieticianDashboard.tsx');
  assert.ok(dietician.includes('partitionDietRequests'));
  assert.ok(dietician.includes('resolveChildName'));
  assert.ok(dietician.includes('childId:'));

  const indexSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', 'index.tsx'), 'utf8');
  assert.ok(indexSrc.split('\n').length < 65, 'app/(app)/index.tsx should be a concise role dispatcher');
  for (const roleName of [
    'parent',
    'therapist',
    'lead_therapist',
    'center_head',
    'dietician',
    'clinical_psychologist',
    'platform_admin',
  ]) {
    assert.ok(indexSrc.includes(`case '${roleName}'`), `app/(app)/index.tsx missing switch branch for ${roleName}`);
  }
});

test('firstName preserves clinical honorifics, sign-out layout never self-redirects to "/", and cards avoid double chevrons/duplicate status pills', () => {
  assert.equal(firstName('Dr. Arun Kumar'), 'Dr. Arun');
  assert.equal(firstName('Dr Rajesh Sharma'), 'Dr Rajesh');
  assert.equal(firstName('Prof. Anita Rao'), 'Prof. Anita');
  assert.equal(firstName('Dr.'), 'Dr.');
  assert.equal(firstName('Priya Patel'), 'Priya');
  assert.equal(firstName('Meera'), 'Meera');

  const appLayoutSrc = fs.readFileSync(path.join(ROOT, 'app', '(app)', '_layout.tsx'), 'utf8');
  assert.equal(
    appLayoutSrc.includes('<Redirect href="/"'),
    false,
    'app/(app)/_layout.tsx must redirect unauthenticated/signOutPending away from "/" to /(auth) to prevent infinite Redirect loops'
  );
  assert.ok(appLayoutSrc.includes('/(auth)/login'));
  assert.ok(appLayoutSrc.includes('/(auth)/session-recovery'));

  const pendingCardSrc = fs.readFileSync(path.join(ROOT, 'src', 'components', 'dashboard', 'PendingActionCard.tsx'), 'utf8');
  const timelineSrc = fs.readFileSync(path.join(ROOT, 'src', 'components', 'dashboard', 'TimelineItem.tsx'), 'utf8');
  assert.equal(pendingCardSrc.includes("variant={onPress ? 'interactive'"), false);
  assert.equal(timelineSrc.includes('variant="interactive"'), false);

  const platformAdmin = fs.readFileSync(path.join(ROOT, 'src', 'components', 'dashboards', 'PlatformAdminDashboard.tsx'), 'utf8');
  assert.equal(platformAdmin.includes('tagLabel={status.toUpperCase()}'), false);
  const dietician = fs.readFileSync(path.join(ROOT, 'src', 'components', 'dashboards', 'DieticianDashboard.tsx'), 'utf8');
  assert.equal(dietician.includes('tagLabel={status.replace'), false);
});
