import React from 'react';
import { useAuth } from '../../src/auth/AuthProvider';
import { EmptyState, Screen } from '../../src/components/Ui';
import { DashboardSkeleton } from '../../src/components/dashboard';
import {
  CenterHeadDashboard,
  ClinicalPsychologistDashboard,
  DieticianDashboard,
  LeadTherapistDashboard,
  ParentDashboard,
  PlatformAdminDashboard,
  TherapistDashboard,
} from '../../src/components/dashboards';

export default function Home() {
  const { state } = useAuth();
  const user = state.user;

  if (!user) {
    return (
      <Screen>
        <DashboardSkeleton />
      </Screen>
    );
  }

  switch (user.role) {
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
      return (
        <Screen>
          <EmptyState
            title="Unsupported Account Role"
            detail="Your account role is not configured for a mobile dashboard."
            icon="shield"
          />
        </Screen>
      );
  }
}
