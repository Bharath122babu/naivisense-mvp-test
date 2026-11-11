import React from 'react';
import { useRouter } from 'expo-router';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import type { Child, Session, HomePlan, Notice, User, Concern } from '../../src/data/domain';
import { firstName, recordId, roleTitle } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  Empty,
  Heading,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
  type Tone,
} from '../../src/components/Ui';
import { ChildCard, SessionCard, ActivePlan } from '../../src/components/DomainCard';
import { Icon } from '../../src/components/Icons';
import { color, round, shadow, space, typography } from '../../src/theme/tokens';

export default function Home() {
  const { state } = useAuth();
  const user = state.user!;
  const role = user.role;

  switch (role) {
    case 'parent':
      return <ParentDashboard user={user} />;
    case 'therapist':
      return <TherapistDashboard user={user} />;
    case 'lead_therapist':
      return <LeadTherapistDashboard user={user} />;
    case 'center_head':
      return <CenterHeadDashboard user={user} />;
    case 'dietician':
      return <DieticianDashboard user={user} />;
    case 'clinical_psychologist':
      return <ClinicalPsychologistDashboard user={user} />;
    case 'platform_admin':
      return <PlatformAdminDashboard user={user} />;
    default:
      return <ParentDashboard user={user} />;
  }
}

// -------------------------------------------------------------
// 1. PARENT DASHBOARD
// -------------------------------------------------------------
function ParentDashboard({ user }: { user: User }) {
  const router = useRouter();
  const id = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [id]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [id]);
  const notifications = useRemote<Notice[]>(() => data.utility.notifications(), [id]);

  const firstChildId = children.data?.[0]?._id;
  const homePlan = useRemote<HomePlan | null>(
    () => (firstChildId ? data.care.homePlan(firstChildId) : Promise.resolve(null)),
    [firstChildId]
  );

  const isRefreshing = children.loading || upcoming.loading || notifications.loading || homePlan.loading;
  const refresh = async () => {
    await Promise.allSettled([
      children.reload(),
      upcoming.reload(),
      notifications.reload(),
      homePlan.reload(),
    ]);
  };

  const unreadNotices = notifications.data?.filter((n) => !n.is_read) ?? [];

  return (
    <Screen refreshControl={<RefreshControl refreshing={isRefreshing} onRefresh={() => void refresh()} tintColor={color.primary} />}>
      <DashboardHero
        eyebrow="Family Care Workspace"
        title={`Hello, ${firstName(user.name)}`}
        subtitle="Stay updated on your child's sessions, home activities, and care journey."
        roleTag="Parent"
        roleTone="teal"
      />

      {/* Unread Notifications Alert */}
      {unreadNotices.length > 0 ? (
        <NoticeBanner
          tone="info"
          title={`${unreadNotices.length} New Update${unreadNotices.length > 1 ? 's' : ''}`}
          message="Your centre has shared new updates regarding your care schedule or clinical notes."
        />
      ) : null}

      {/* Metrics Row */}
      <View style={dashStyles.statsRow}>
        <MetricCard
          label="Children in Care"
          value={children.loading ? '…' : children.data?.length ?? 0}
          icon="users"
          tone="teal"
        />
        <MetricCard
          label="Upcoming Sessions"
          value={upcoming.loading ? '…' : upcoming.data?.length ?? 0}
          icon="calendar"
          tone="blue"
        />
      </View>

      {/* Children Section */}
      <SectionHeading
        count={children.data?.length}
        actionLabel={children.data && children.data.length > 3 ? 'View all' : undefined}
        onAction={() => router.push('/(app)/children')}
      >
        My Children
      </SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
        {children.data?.length ? (
          children.data.slice(0, 3).map((child) => (
            <ChildCard
              key={child._id}
              child={child}
              onPress={() => router.push({ pathname: '/(app)/child/[id]', params: { id: child._id } })}
            />
          ))
        ) : (
          <Empty
            title="No children enrolled yet"
            detail="Your care centre will enroll your child and assign their care team."
            icon="users"
          />
        )}
      </LoadState>

      {/* Upcoming Sessions Section */}
      <SectionHeading
        count={upcoming.data?.length}
        actionLabel={upcoming.data && upcoming.data.length > 3 ? 'View schedule' : undefined}
        onAction={() => router.push('/(app)/sessions')}
      >
        Upcoming Sessions
      </SectionHeading>
      <LoadState loading={upcoming.loading} error={upcoming.error} retry={() => void upcoming.reload()}>
        {upcoming.data?.length ? (
          upcoming.data.slice(0, 3).map((session) => (
            <SessionCard
              key={session._id}
              session={session}
              onPress={() => router.push({ pathname: '/(app)/session/[id]', params: { id: session._id } })}
            />
          ))
        ) : (
          <Empty
            title="No upcoming sessions"
            detail="When sessions are scheduled by your therapist, they will appear here."
            icon="calendar"
          />
        )}
      </LoadState>

      {/* Active Home Plan Section */}
      {homePlan.data ? (
        <>
          <SectionHeading>Active Home Activities</SectionHeading>
          <ActivePlan plan={homePlan.data} />
        </>
      ) : null}

      {/* Quick Access Tools */}
      <SectionHeading>Quick Access</SectionHeading>
      <Panel>
        <RecordRow
          title="Clinical Chat Assistant"
          description="Ask questions about your child's home activities and care."
          icon="chat"
          onPress={() => router.push('/(app)/chat')}
        />
        <RecordRow
          title="Notifications & Alerts"
          description="Centre announcements and session reminders."
          icon="bell"
          onPress={() => router.push('/(app)/notifications')}
        />
      </Panel>
    </Screen>
  );
}

// -------------------------------------------------------------
// 2. THERAPIST DASHBOARD
// -------------------------------------------------------------
function TherapistDashboard({ user }: { user: User }) {
  const router = useRouter();
  const id = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [id]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [id]);
  const todaySessions = useRemote<Session[]>(() => data.sessions.today(), [id]);
  const followups = useRemote<Record<string, unknown>[]>(() => data.sessions.followups(), [id]);

  const isRefreshing = children.loading || upcoming.loading || todaySessions.loading || followups.loading;
  const refresh = async () => {
    await Promise.allSettled([
      children.reload(),
      upcoming.reload(),
      todaySessions.reload(),
      followups.reload(),
    ]);
  };

  return (
    <Screen refreshControl={<RefreshControl refreshing={isRefreshing} onRefresh={() => void refresh()} tintColor={color.primary} />}>
      <DashboardHero
        eyebrow="Clinical Workspace"
        title={`Hello, ${firstName(user.name)}`}
        subtitle="Manage assigned children, conduct sessions, and update clinical notes."
        roleTag="Therapist"
        roleTone="blue"
      />

      {/* Follow-up Action Banner */}
      {followups.data && followups.data.length > 0 ? (
        <NoticeBanner
          tone="warning"
          title={`${followups.data.length} Clinical Follow-up${followups.data.length > 1 ? 's' : ''} Pending`}
          message="Complete pending session documentation and parent follow-up notes."
        />
      ) : null}

      {/* Metrics Row */}
      <View style={dashStyles.statsRow}>
        <MetricCard
          label="Today's Sessions"
          value={todaySessions.loading ? '…' : todaySessions.data?.length ?? 0}
          icon="clock"
          tone="teal"
        />
        <MetricCard
          label="Assigned Children"
          value={children.loading ? '…' : children.data?.length ?? 0}
          icon="users"
          tone="blue"
        />
      </View>

      {/* Today's Schedule */}
      <SectionHeading count={todaySessions.data?.length}>Today's Schedule</SectionHeading>
      <LoadState loading={todaySessions.loading} error={todaySessions.error} retry={() => void todaySessions.reload()}>
        {todaySessions.data?.length ? (
          todaySessions.data.map((session) => (
            <SessionCard
              key={session._id}
              session={session}
              onPress={() => router.push({ pathname: '/(app)/session/[id]', params: { id: session._id } })}
            />
          ))
        ) : (
          <Empty
            title="No sessions scheduled for today"
            detail="Check upcoming sessions or schedule a new clinical appointment."
            icon="calendar"
          />
        )}
      </LoadState>

      {/* Upcoming Sessions */}
      <SectionHeading
        count={upcoming.data?.length}
        actionLabel="Schedule session"
        onAction={() => router.push('/(app)/session/new')}
      >
        Upcoming Sessions
      </SectionHeading>
      <LoadState loading={upcoming.loading} error={upcoming.error} retry={() => void upcoming.reload()}>
        {upcoming.data?.length ? (
          upcoming.data.slice(0, 3).map((session) => (
            <SessionCard
              key={session._id}
              session={session}
              onPress={() => router.push({ pathname: '/(app)/session/[id]', params: { id: session._id } })}
            />
          ))
        ) : (
          <Empty title="No upcoming sessions" icon="calendar" />
        )}
      </LoadState>

      {/* Assigned Children */}
      <SectionHeading
        count={children.data?.length}
        actionLabel={children.data && children.data.length > 3 ? 'View all' : undefined}
        onAction={() => router.push('/(app)/children')}
      >
        Assigned Children
      </SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
        {children.data?.length ? (
          children.data.slice(0, 3).map((child) => (
            <ChildCard
              key={child._id}
              child={child}
              onPress={() => router.push({ pathname: '/(app)/child/[id]', params: { id: child._id } })}
            />
          ))
        ) : (
          <Empty title="No children assigned" detail="Assigned cases will appear here." icon="users" />
        )}
      </LoadState>

      {/* Clinical Tools */}
      <SectionHeading>Clinical Tools</SectionHeading>
      <Panel>
        <RecordRow
          title="Clinical AI Workspace"
          description="Evidence-backed drafts, speech prompts, and goal assistance."
          icon="workspace"
          onPress={() => router.push('/(app)/workspace')}
        />
        <RecordRow
          title="Record New Assessment"
          description="Evaluate developmental milestones and domain scores."
          icon="file-text"
          onPress={() => router.push('/(app)/assessment/new')}
        />
      </Panel>
    </Screen>
  );
}

// -------------------------------------------------------------
// 3. LEAD THERAPIST DASHBOARD
// -------------------------------------------------------------
function LeadTherapistDashboard({ user }: { user: User }) {
  const router = useRouter();
  const id = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [id]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [id]);
  const verification = useRemote<Record<string, unknown>[]>(() => data.utility.verification(), [id]);
  const concerns = useRemote<Concern[]>(() => data.concerns.list(undefined, 'open'), [id]);

  const isRefreshing = children.loading || upcoming.loading || verification.loading || concerns.loading;
  const refresh = async () => {
    await Promise.allSettled([children.reload(), upcoming.reload(), verification.reload(), concerns.reload()]);
  };

  return (
    <Screen refreshControl={<RefreshControl refreshing={isRefreshing} onRefresh={() => void refresh()} tintColor={color.primary} />}>
      <DashboardHero
        eyebrow="Clinical Supervision"
        title={`Hello, ${firstName(user.name)}`}
        subtitle="Supervise therapy outcomes, review notes, and approve clinical logs."
        roleTag="Lead Therapist"
        roleTone="purple"
      />

      {/* Open Concerns Banner */}
      {concerns.data && concerns.data.length > 0 ? (
        <NoticeBanner
          tone="warning"
          title={`${concerns.data.length} Open Concern${concerns.data.length > 1 ? 's' : ''} Awaiting Action`}
          message="Supervisory clinical review and guidance required for reported patient concerns."
        />
      ) : null}

      <View style={dashStyles.statsRow}>
        <MetricCard
          label="Open Concerns"
          value={concerns.loading ? '…' : concerns.data?.length ?? 0}
          icon="alert-circle"
          tone="amber"
        />
        <MetricCard
          label="Pending Reviews"
          value={verification.loading ? '…' : verification.data?.length ?? 0}
          icon="check-circle"
          tone="amber"
        />
        <MetricCard
          label="Active Children"
          value={children.loading ? '…' : children.data?.length ?? 0}
          icon="users"
          tone="blue"
        />
      </View>

      {/* Concern Review Queue matching Flutter LeadTherapistHomeScreen */}
      <SectionHeading
        count={concerns.data?.length}
        actionLabel="View all concerns"
        onAction={() => router.push('/(app)/concerns')}
      >
        Concern Review Queue
      </SectionHeading>
      <LoadState loading={concerns.loading} error={concerns.error} retry={() => void concerns.reload()}>
        {concerns.data?.length ? (
          concerns.data.slice(0, 4).map((c) => (
            <Panel key={c._id}>
              <RecordRow
                title={`${c.category.toUpperCase()}: ${c.description}`}
                description={`Reported by ${c.created_by_role} · Status: ${c.status}`}
                icon="alert-circle"
                right="Resolve"
                onPress={() => router.push({ pathname: '/(app)/concerns', params: { childId: c.child_id } })}
              />
            </Panel>
          ))
        ) : (
          <Empty title="No open concerns" detail="No caregiver or therapist concerns currently require review." icon="check-circle" />
        )}
      </LoadState>

      <SectionHeading count={verification.data?.length} actionLabel="Open reviews" onAction={() => router.push('/(app)/reviews')}>
        Supervision & Verification
      </SectionHeading>
      <LoadState loading={verification.loading} error={verification.error} retry={() => void verification.reload()}>
        {verification.data?.length ? (
          verification.data.slice(0, 4).map((item, idx) => (
            <Panel key={String(item._id || idx)}>
              <RecordRow
                title={String(item.title || item.type || 'Clinical Verification Record')}
                description={String(item.description || item.reason || 'Pending supervisory sign-off')}
                icon="shield"
                onPress={() => router.push('/(app)/verification')}
              />
            </Panel>
          ))
        ) : (
          <Empty title="All clinical logs are verified" detail="No pending reviews require your action." icon="check-circle" />
        )}
      </LoadState>

      <SectionHeading count={upcoming.data?.length}>Centre Session Oversight</SectionHeading>
      <LoadState loading={upcoming.loading} error={upcoming.error} retry={() => void upcoming.reload()}>
        {upcoming.data?.length ? (
          upcoming.data.slice(0, 3).map((session) => (
            <SessionCard
              key={session._id}
              session={session}
              onPress={() => router.push({ pathname: '/(app)/session/[id]', params: { id: session._id } })}
            />
          ))
        ) : (
          <Empty title="No upcoming sessions" icon="calendar" />
        )}
      </LoadState>

      <SectionHeading>Clinical Oversight Tools</SectionHeading>
      <Panel>
        <RecordRow
          title="Concern Review Queue"
          description="Review, supervise, and resolve caregiver and therapy concerns."
          icon="alert-circle"
          onPress={() => router.push('/(app)/concerns')}
        />
        <RecordRow
          title="Clinical Review Queue"
          description="Approve therapy notes and change requests."
          icon="reviews"
          onPress={() => router.push('/(app)/reviews')}
        />
        <RecordRow
          title="AI Clinical Workspace"
          description="Oversee reference generation and care plans."
          icon="workspace"
          onPress={() => router.push('/(app)/workspace')}
        />
      </Panel>
    </Screen>
  );
}

// -------------------------------------------------------------
// 4. CENTRE HEAD DASHBOARD
// -------------------------------------------------------------
function CenterHeadDashboard({ user }: { user: User }) {
  const router = useRouter();
  const id = recordId(user);

  const centre = useRemote<Record<string, unknown>>(() => data.centre.profile(), [id]);
  const children = useRemote<Child[]>(() => data.children.list(), [id]);
  const staff = useRemote<User[]>(() => data.users.staff(), [id]);
  const requests = useRemote<Record<string, unknown>[]>(() => data.centre.requests(), [id]);

  const isRefreshing = centre.loading || children.loading || staff.loading || requests.loading;
  const refresh = async () => {
    await Promise.allSettled([centre.reload(), children.reload(), staff.reload(), requests.reload()]);
  };

  const centreName = String(centre.data?.center_name || centre.data?.name || 'Care Centre');

  return (
    <Screen refreshControl={<RefreshControl refreshing={isRefreshing} onRefresh={() => void refresh()} tintColor={color.primary} />}>
      <DashboardHero
        eyebrow="Centre Operations"
        title={centreName}
        subtitle="Operational overview, enrolments, staff management, and approvals."
        roleTag="Centre Head"
        roleTone="blue"
      />

      {/* Join Requests Alert */}
      {requests.data && requests.data.length > 0 ? (
        <NoticeBanner
          tone="warning"
          title={`${requests.data.length} Membership Request${requests.data.length > 1 ? 's' : ''}`}
          message="Parents or staff members have requested access to your centre."
        />
      ) : null}

      <View style={dashStyles.statsRow}>
        <MetricCard
          label="Enrolled Children"
          value={children.loading ? '…' : children.data?.length ?? 0}
          icon="users"
          tone="teal"
        />
        <MetricCard
          label="Staff Members"
          value={staff.loading ? '…' : staff.data?.length ?? 0}
          icon="activity"
          tone="blue"
        />
      </View>

      <SectionHeading
        count={requests.data?.length}
        actionLabel={requests.data && requests.data.length > 0 ? 'Manage' : undefined}
        onAction={() => router.push('/(app)/members')}
      >
        Pending Access Requests
      </SectionHeading>
      <LoadState loading={requests.loading} error={requests.error} retry={() => void requests.reload()}>
        {requests.data?.length ? (
          requests.data.slice(0, 3).map((req, idx) => (
            <Panel key={String(req._id || idx)}>
              <RecordRow
                title={String(req.name || req.phone || 'Membership request')}
                description={String(req.role ? `Role: ${req.role}` : 'Pending centre verification')}
                icon="users"
                onPress={() => router.push('/(app)/members')}
              />
            </Panel>
          ))
        ) : (
          <Empty title="No pending join requests" detail="New parent and staff registrations will appear here." icon="users" />
        )}
      </LoadState>

      <SectionHeading count={children.data?.length} actionLabel="Enroll child" onAction={() => router.push('/(app)/child/new')}>
        Children Directory
      </SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
        {children.data?.length ? (
          children.data.slice(0, 3).map((child) => (
            <ChildCard
              key={child._id}
              child={child}
              onPress={() => router.push({ pathname: '/(app)/child/[id]', params: { id: child._id } })}
            />
          ))
        ) : (
          <Empty title="No children enrolled" icon="users" />
        )}
      </LoadState>

      <SectionHeading>Operations & Governance</SectionHeading>
      <Panel>
        <RecordRow
          title="Team & Staff Management"
          description="View active therapists, psychologists, and specialists."
          icon="users"
          onPress={() => router.push('/(app)/team')}
        />
        <RecordRow
          title="AI Clinical Workspace"
          description="Configure centre clinical reference models and documents."
          icon="workspace"
          onPress={() => router.push('/(app)/workspace')}
        />
        <RecordRow
          title="Payment Records"
          description="Track care fees and centre invoices."
          icon="credit-card"
          onPress={() => router.push('/(app)/payments')}
        />
      </Panel>
    </Screen>
  );
}

// -------------------------------------------------------------
// 5. DIETICIAN DASHBOARD
// -------------------------------------------------------------
function DieticianDashboard({ user }: { user: User }) {
  const router = useRouter();
  const id = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [id]);
  const dietRequests = useRemote<Record<string, unknown>[]>(() => data.utility.dietRequests(), [id]);

  const isRefreshing = children.loading || dietRequests.loading;
  const refresh = async () => {
    await Promise.allSettled([children.reload(), dietRequests.reload()]);
  };

  return (
    <Screen refreshControl={<RefreshControl refreshing={isRefreshing} onRefresh={() => void refresh()} tintColor={color.primary} />}>
      <DashboardHero
        eyebrow="Nutritional Guidance"
        title={`Hello, ${firstName(user.name)}`}
        subtitle="Manage diet plan requests, meal logging, and child nutritional plans."
        roleTag="Dietician"
        roleTone="amber"
      />

      {dietRequests.data && dietRequests.data.length > 0 ? (
        <NoticeBanner
          tone="warning"
          title={`${dietRequests.data.length} Diet Request${dietRequests.data.length > 1 ? 's' : ''} Pending`}
          message="Review parent submissions and author personalized nutritional plans."
        />
      ) : null}

      <View style={dashStyles.statsRow}>
        <MetricCard
          label="Pending Diet Requests"
          value={dietRequests.loading ? '…' : dietRequests.data?.length ?? 0}
          icon="diet"
          tone="amber"
        />
        <MetricCard
          label="Children in Care"
          value={children.loading ? '…' : children.data?.length ?? 0}
          icon="users"
          tone="teal"
        />
      </View>

      <SectionHeading
        count={dietRequests.data?.length}
        actionLabel="View all requests"
        onAction={() => router.push('/(app)/diet/requests')}
      >
        Pending Diet Requests
      </SectionHeading>
      <LoadState loading={dietRequests.loading} error={dietRequests.error} retry={() => void dietRequests.reload()}>
        {dietRequests.data?.length ? (
          dietRequests.data.slice(0, 4).map((req, idx) => (
            <Panel key={String(req._id || idx)}>
              <RecordRow
                title={String(req.child_name || req.title || 'Diet Consultation Request')}
                description={String(req.clinical_reason || req.notes || 'Pending clinical authoring')}
                icon="diet"
                onPress={() => router.push('/(app)/diet/requests')}
              />
            </Panel>
          ))
        ) : (
          <Empty title="No pending diet requests" detail="New dietary consultations will appear here." icon="diet" />
        )}
      </LoadState>

      <SectionHeading count={children.data?.length}>Children Under Care</SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
        {children.data?.length ? (
          children.data.slice(0, 3).map((child) => (
            <ChildCard
              key={child._id}
              child={child}
              onPress={() => router.push({ pathname: '/(app)/child/[id]', params: { id: child._id } })}
            />
          ))
        ) : (
          <Empty title="No children found" icon="users" />
        )}
      </LoadState>

      <SectionHeading>Nutritional Actions</SectionHeading>
      <Panel>
        <RecordRow
          title="Author New Diet Plan"
          description="Create structured weekly meal and hydration guidance."
          icon="plus"
          onPress={() => router.push('/(app)/diet/new')}
        />
      </Panel>
    </Screen>
  );
}

// -------------------------------------------------------------
// 6. CLINICAL PSYCHOLOGIST DASHBOARD
// -------------------------------------------------------------
function ClinicalPsychologistDashboard({ user }: { user: User }) {
  const router = useRouter();
  const id = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [id]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [id]);
  const followups = useRemote<Record<string, unknown>[]>(() => data.sessions.followups(), [id]);

  const isRefreshing = children.loading || upcoming.loading || followups.loading;
  const refresh = async () => {
    await Promise.allSettled([children.reload(), upcoming.reload(), followups.reload()]);
  };

  return (
    <Screen refreshControl={<RefreshControl refreshing={isRefreshing} onRefresh={() => void refresh()} tintColor={color.primary} />}>
      <DashboardHero
        eyebrow="Psychology & Behavioral Health"
        title={`Hello, ${firstName(user.name)}`}
        subtitle="Standardized psychological assessments, behavior tracking, and therapy."
        roleTag="Clinical Psychologist"
        roleTone="purple"
      />

      <View style={dashStyles.statsRow}>
        <MetricCard
          label="Active Children"
          value={children.loading ? '…' : children.data?.length ?? 0}
          icon="users"
          tone="teal"
        />
        <MetricCard
          label="Upcoming Sessions"
          value={upcoming.loading ? '…' : upcoming.data?.length ?? 0}
          icon="calendar"
          tone="blue"
        />
      </View>

      <SectionHeading
        count={children.data?.length}
        actionLabel="Record assessment"
        onAction={() => router.push('/(app)/assessment/new')}
      >
        Children Under Evaluation
      </SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
        {children.data?.length ? (
          children.data.slice(0, 3).map((child) => (
            <ChildCard
              key={child._id}
              child={child}
              onPress={() => router.push({ pathname: '/(app)/child/[id]', params: { id: child._id } })}
            />
          ))
        ) : (
          <Empty title="No children assigned" icon="users" />
        )}
      </LoadState>

      <SectionHeading count={upcoming.data?.length}>Upcoming Clinical Sessions</SectionHeading>
      <LoadState loading={upcoming.loading} error={upcoming.error} retry={() => void upcoming.reload()}>
        {upcoming.data?.length ? (
          upcoming.data.slice(0, 3).map((session) => (
            <SessionCard
              key={session._id}
              session={session}
              onPress={() => router.push({ pathname: '/(app)/session/[id]', params: { id: session._id } })}
            />
          ))
        ) : (
          <Empty title="No upcoming sessions" icon="calendar" />
        )}
      </LoadState>

      <SectionHeading>Clinical Psychology Tools</SectionHeading>
      <Panel>
        <RecordRow
          title="New Developmental Assessment"
          description="Evaluate social, cognitive, motor, and sensory domains."
          icon="file-text"
          onPress={() => router.push('/(app)/assessment/new')}
        />
        <RecordRow
          title="Clinical AI Workspace"
          description="Diagnostic reference queries and evidence summaries."
          icon="workspace"
          onPress={() => router.push('/(app)/workspace')}
        />
      </Panel>
    </Screen>
  );
}

// -------------------------------------------------------------
// 7. PLATFORM ADMINISTRATOR DASHBOARD
// -------------------------------------------------------------
function PlatformAdminDashboard({ user }: { user: User }) {
  const router = useRouter();
  const id = recordId(user);

  const centres = useRemote<Record<string, unknown>[]>(() => data.centre.approvals(), [id]);
  const referenceJobs = useRemote<Record<string, unknown>[]>(() => data.centre.referenceJobs(), [id]);

  const isRefreshing = centres.loading || referenceJobs.loading;
  const refresh = async () => {
    await Promise.allSettled([centres.reload(), referenceJobs.reload()]);
  };

  return (
    <Screen refreshControl={<RefreshControl refreshing={isRefreshing} onRefresh={() => void refresh()} tintColor={color.primary} />}>
      <DashboardHero
        eyebrow="Platform Administration"
        title="NaiviSense Operations"
        subtitle="Manage centre tenant approvals, compliance, and clinical AI jobs."
        roleTag="Platform Admin"
        roleTone="blue"
      />

      <View style={dashStyles.statsRow}>
        <MetricCard
          label="Registered Centres"
          value={centres.loading ? '…' : centres.data?.length ?? 0}
          icon="centres"
          tone="blue"
        />
        <MetricCard
          label="AI Indexing Jobs"
          value={referenceJobs.loading ? '…' : referenceJobs.data?.length ?? 0}
          icon="activity"
          tone="teal"
        />
      </View>

      <SectionHeading
        count={centres.data?.length}
        actionLabel="Manage all centres"
        onAction={() => router.push('/(app)/centres')}
      >
        Centres & Tenant Status
      </SectionHeading>
      <LoadState loading={centres.loading} error={centres.error} retry={() => void centres.reload()}>
        {centres.data?.length ? (
          centres.data.slice(0, 6).map((centre, idx) => (
            <Panel key={String(centre._id || idx)}>
              <RecordRow
                title={String(centre.center_name || centre.name || 'Centre Record')}
                description={`Status: ${String(centre.status || 'Active')} · Code: ${String(centre.code || 'N/A')}`}
                icon="centres"
                right={String(centre.status || 'Verified')}
                onPress={() => router.push('/(app)/centres')}
              />
            </Panel>
          ))
        ) : (
          <Empty title="No centres found" detail="Registered centres will appear here." icon="centres" />
        )}
      </LoadState>

      <SectionHeading>Platform Utilities</SectionHeading>
      <Panel>
        <RecordRow
          title="Clinical Reference Indexing Jobs"
          description="View vector embeddings and clinical document processing."
          icon="workspace"
          onPress={() => router.push('/(app)/reference-jobs')}
        />
        <RecordRow
          title="Centres Management"
          description="Approve, suspend, or configure partner centres."
          icon="centres"
          onPress={() => router.push('/(app)/centres')}
        />
      </Panel>
    </Screen>
  );
}

// -------------------------------------------------------------
// SHARED REUSABLE DASHBOARD WIDGETS
// -------------------------------------------------------------

function DashboardHero({
  eyebrow,
  title,
  subtitle,
  roleTag,
  roleTone = 'blue',
}: {
  eyebrow: string;
  title: string;
  subtitle: string;
  roleTag: string;
  roleTone?: Tone;
}) {
  return (
    <View style={dashStyles.heroContainer}>
      <View style={dashStyles.heroTopRow}>
        <Text style={dashStyles.heroEyebrow}>{eyebrow.toUpperCase()}</Text>
        <Tag tone={roleTone} size="compact">
          {roleTag}
        </Tag>
      </View>
      <Text accessibilityRole="header" style={dashStyles.heroTitle}>
        {title}
      </Text>
      <Text style={dashStyles.heroSubtitle}>{subtitle}</Text>
    </View>
  );
}

function MetricCard({
  label,
  value,
  icon,
  tone = 'blue',
}: {
  label: string;
  value: number | string;
  icon: any;
  tone?: 'blue' | 'teal' | 'amber';
}) {
  const iconColor = {
    blue: color.primary,
    teal: color.teal,
    amber: color.warning,
  }[tone];

  const iconBg = {
    blue: color.primaryPale,
    teal: color.tealPale,
    amber: color.warningPale,
  }[tone];

  return (
    <Panel style={dashStyles.metricCard}>
      <View style={[dashStyles.metricIconBox, { backgroundColor: iconBg }]}>
        <Icon name={icon} size={20} color={iconColor} />
      </View>
      <Text style={dashStyles.metricValue}>{value}</Text>
      <Text style={dashStyles.metricLabel}>{label}</Text>
    </Panel>
  );
}

const dashStyles = StyleSheet.create({
  heroContainer: {
    marginBottom: space.lg,
    paddingTop: space.xs,
  },
  heroTopRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    marginBottom: 6,
  },
  heroEyebrow: {
    color: color.teal,
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.bold,
    letterSpacing: 1.1,
  },
  heroTitle: {
    fontSize: typography.size.titleLg,
    fontWeight: typography.weight.heavy,
    color: color.ink,
    letterSpacing: -0.3,
  },
  heroSubtitle: {
    fontSize: typography.size.body,
    color: color.inkSecondary,
    lineHeight: 20,
    marginTop: 4,
  },
  statsRow: {
    flexDirection: 'row',
    gap: space.md,
    marginBottom: space.sm,
  },
  metricCard: {
    flex: 1,
    padding: space.md,
    alignItems: 'flex-start',
  },
  metricIconBox: {
    width: 36,
    height: 36,
    borderRadius: round.md,
    justifyContent: 'center',
    alignItems: 'center',
    marginBottom: space.sm,
  },
  metricValue: {
    fontSize: typography.size.titleLg,
    fontWeight: typography.weight.heavy,
    color: color.ink,
    letterSpacing: -0.3,
  },
  metricLabel: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    fontWeight: typography.weight.medium,
    marginTop: 2,
  },
});
