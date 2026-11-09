import 'package:naivisense/features/center_head/widgets/recent_activity_section.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/theme/app_theme.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/features/sessions/session_hub.dart';
import 'package:naivisense/features/assessments/screens/assessment_result_screen.dart';
import 'package:naivisense/features/assessments/screens/assessment_wizard_screen.dart';
import 'package:naivisense/features/auth/screens/account_password_screen.dart';
import 'package:naivisense/features/auth/screens/centre_status_screen.dart';
import 'package:naivisense/features/auth/screens/join_centre_screen.dart';
import 'package:naivisense/features/auth/screens/login_screen.dart';
import 'package:naivisense/features/auth/screens/password_recovery_screen.dart';
import 'package:naivisense/features/center_head/screens/admin_child_report_screen.dart';
import 'package:naivisense/features/center_head/screens/center_head_home_screen.dart';
import 'package:naivisense/features/center_head/screens/centre_profile_screen.dart';
import 'package:naivisense/features/center_head/screens/enrollment_wizard_screen.dart';
import 'package:naivisense/features/center_head/screens/join_requests_screen.dart';
import 'package:naivisense/features/center_head/screens/notifications_screen.dart';
import 'package:naivisense/features/center_head/screens/parent_enrollment_screen.dart';
import 'package:naivisense/features/center_head/screens/payments_screen.dart';
import 'package:naivisense/features/center_head/screens/profile_screen.dart';
import 'package:naivisense/features/center_head/screens/reference_jobs_screen.dart';
import 'package:naivisense/features/center_head/screens/settings_screen.dart';
import 'package:naivisense/features/center_head/screens/therapist_enrollment_wizard_screen.dart';
import 'package:naivisense/features/center_head/screens/verification_queue_screen.dart';
import 'package:naivisense/features/center_head/widgets/google_calendar_card.dart';
import 'package:naivisense/features/clinical_psychologist/screens/clinical_psychologist_home_screen.dart';
import 'package:naivisense/features/dietician/screens/create_diet_chart_screen.dart';
import 'package:naivisense/features/dietician/screens/dietician_child_profile_screen.dart';
import 'package:naivisense/features/dietician/screens/dietician_home_screen.dart';
import 'package:naivisense/features/lead_therapist/screens/lead_therapist_home_screen.dart';
import 'package:naivisense/features/parent/screens/assessment_report_screen.dart';
import 'package:naivisense/features/parent/screens/chatbot_screen.dart';
import 'package:naivisense/features/parent/screens/child_detail_screen.dart';
import 'package:naivisense/features/parent/screens/parent_home_screen.dart';
import 'package:naivisense/features/parent/screens/raise_alert_screen.dart';
import 'package:naivisense/features/parent/screens/session_detail_screen.dart';
import 'package:naivisense/features/platform_admin/screens/platform_admin_screen.dart';
import 'package:naivisense/features/reports/screens/weekly_report_screen.dart';
import 'package:naivisense/features/therapist/screens/create_session_screen.dart';
import 'package:naivisense/features/therapist/screens/edit_session_screen.dart';
import 'package:naivisense/features/therapist/screens/session_notes_screen.dart';
import 'package:naivisense/features/therapist/screens/therapist_child_profile_screen.dart';
import 'package:naivisense/features/therapist/screens/therapist_home_screen.dart';
import 'package:naivisense/features/therapist/screens/therapist_profile_screen.dart';
import 'package:naivisense/features/videos/screens/protected_video_screen.dart';

const child = ChildModel(
  id: 'child',
  name: 'Akshat Sharma',
  ageYears: 6,
  diagnosis: ['Speech delay'],
  severity: 'mild',
  centerId: 'head',
  therapists: [],
  parentId: 'parent',
);
final session = SessionModel.fromJson({
  '_id': 'session',
  'child_id': 'child',
  'therapist_id': 'head',
  'therapy_type': 'speech',
  'scheduled_at': '2030-10-22T10:00:00Z',
  'duration_minutes': 45,
  'status': 'scheduled',
});
final snapshot = AssessmentSnapshot.fromJson({
  'type': 'monthly',
  'date': '2026-10-01',
  'assessed_by': 'therapist',
  'is_complete': true,
  'overall_score_pct': 65,
  'domain_scores': {'attention': 65, 'fine_motor': 60},
  'general_notes': 'Continue the approved care plan.',
});
final assessment = AssessmentModel(
  id: 'assessment',
  childId: 'child',
  latest: snapshot,
);
const childJson = {
  '_id': 'child',
  'name': 'Akshat Sharma',
  'dob': '2020-01-01',
  'age_years': 6,
  'gender': 'boy',
  'diagnosis': ['Speech delay'],
  'severity': 'mild',
  'center_id': 'head',
  'parent_id': 'parent',
  'therapists': [],
};

class DesignApi extends ApiService {
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    final dynamic data;
    if (path == '/home-plans/active' || path == '/diet-plans/active') {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        response: Response(
          requestOptions: RequestOptions(path: path),
          statusCode: 404,
          data: {
            'error': {'code': 'NOT_FOUND', 'message': 'No active plan'},
          },
        ),
        type: DioExceptionType.badResponse,
      );
    }
    if (path == '/sessions/notes-owed-count') {
      data = {'count': 0};
    } else if (path == '/sessions/next') {
      data = null;
    } else if (path == '/session-feedback/summary') {
      data = <String, dynamic>{};
    } else if (path == '/children') {
      data = [childJson];
    } else if (path == '/children/child') {
      data = childJson;
    } else if (path == '/centre') {
      data = {
        'center_name': 'Care Centre',
        'centre_code': 'NVS-BEN-0001',
        'status': 'active',
        'city': 'Bengaluru',
      };
    } else if (path == '/payments/summary') {
      data = {'count': 0, 'total_paid_paise': 0, 'total_pending_paise': 0};
    } else if (path == '/google/status') {
      data = {'connected': false, 'configured': false};
    } else if (path.startsWith('/reports/')) {
      data = {
        'child_id': 'child',
        'sessions_by_week': [],
        'compliance': <String, dynamic>{
          'total_logged': 3,
          'approved': 2,
          'percentage': 66.7,
        },
      };
    } else if (path == '/ai/status') {
      data = {'available': false};
    } else if (path == '/users/me') {
      data = {
        '_id': 'head',
        'name': 'Ananya Sharma',
        'role': 'center_head',
        'phone': '+919876543210',
        'email': 'head@example.com',
      };
    } else {
      data = [];
    }
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: data as T,
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {dynamic data}) async => Response<T>(
    requestOptions: RequestOptions(path: path),
    statusCode: 200,
    data:
        <String, dynamic>{
              '_id': 'thread',
              'child_id': 'child',
              'child_name': 'Akshat Sharma',
            }
            as T,
  );
}

class DesignAuth extends AuthNotifier {
  DesignAuth({this.guest = false, this.role = 'center_head'});
  final bool guest;
  final String role;
  @override
  Future<AuthState> build() async => guest
      ? const AuthState(status: AuthStatus.unauthenticated)
      : AuthState(
          status: AuthStatus.authenticated,
          user: UserModel(
            id: 'head',
            name: 'Ananya Sharma',
            phone: '+919876543210',
            role: role,
            centreStatus: 'active',
          ),
        );
}

String roleFor(String screen) {
  if (screen.startsWith('Parent') ||
      [
        'ChildDetailScreen',
        'RaiseAlertScreen',
        'SessionDetailScreen',
        'AssessmentReportScreen',
        'ChatbotScreen',
      ].contains(screen))
    return 'parent';
  if (screen.startsWith('Therapist') ||
      screen == 'Clinician AI chat' ||
      [
        'CreateSessionScreen',
        'EditSessionScreen',
        'SessionNotesScreen',
        'AssessmentWizardScreen',
        'AssessmentResultScreen',
      ].contains(screen))
    return 'therapist';
  if (screen.startsWith('Dietician') || screen == 'CreateDietChartScreen')
    return 'dietician';
  if (screen.startsWith('ClinicalPsychologist')) return 'clinical_psychologist';
  if (screen.startsWith('LeadTherapist')) return 'lead_therapist';
  if (screen == 'PlatformAdminScreen') return 'platform_admin';
  return 'center_head';
}

// Screen checks supplement interaction tests at compact, enlarged-text and desktop sizes.
void main() {
  final screens = <String, Widget Function()>{
    'AssessmentResultScreen': () =>
        AssessmentResultScreen(assessment: assessment, child: child),
    'AssessmentWizardScreen': () =>
        const AssessmentWizardScreen(child: child, assessmentType: 'initial'),
    'AccountPasswordScreen': () => const AccountPasswordScreen(),
    'CentreStatusScreen': () => const CentreStatusScreen(),
    'JoinCentreScreen': () => const JoinCentreScreen(),
    'LoginScreen': () => const LoginScreen(),
    'PasswordRecoveryScreen': () => const PasswordRecoveryScreen(),
    'AdminChildReportScreen': () => const AdminChildReportScreen(child: child),
    'CenterHeadHomeScreen': () => const CenterHeadHomeScreen(),
    'CentreProfileScreen': () => const CentreProfileScreen(),
    'EnrollmentWizardScreen': () => const EnrollmentWizardScreen(),
    'JoinRequestsScreen': () => const JoinRequestsScreen(),
    'NotificationsScreen': () => const NotificationsScreen(),
    'ParentEnrollmentScreen': () => const ParentEnrollmentScreen(),
    'PaymentsScreen': () => const PaymentsScreen(),
    'CenterHeadProfileScreen': () => const CenterHeadProfileScreen(),
    'ReferenceJobsScreen': () => const ReferenceJobsScreen(),
    'SettingsScreen': () => const SettingsScreen(),
    'TherapistEnrollmentWizardScreen': () =>
        const TherapistEnrollmentWizardScreen(),
    'VerificationQueueScreen': () => const VerificationQueueScreen(),
    'GoogleCalendarScreen': () => const GoogleCalendarScreen(),
    'ClinicalPsychologistHomeScreen': () =>
        const ClinicalPsychologistHomeScreen(),
    'CreateDietChartScreen': () =>
        const CreateDietChartScreen(childId: 'child'),
    'DieticianChildProfileScreen': () =>
        const DieticianChildProfileScreen(childId: 'child'),
    'DieticianHomeScreen': () => const DieticianHomeScreen(),
    'LeadTherapistHomeScreen': () => const LeadTherapistHomeScreen(),
    'AssessmentReportScreen': () =>
        AssessmentReportScreen(childName: child.name, snapshot: snapshot),
    'ChatbotScreen': () => const ChatbotScreen(),
    'ChildDetailScreen': () => const ChildDetailScreen(child: child),
    'ParentHomeScreen': () => const ParentHomeScreen(),
    'RaiseAlertScreen': () => const RaiseAlertScreen(child: child),
    'SessionDetailScreen': () => SessionDetailScreen(session: session),
    'PlatformAdminScreen': () => const PlatformAdminScreen(),
    'WeeklyReportScreen': () =>
        WeeklyReportScreen(childId: 'child', childName: child.name),
    'CreateSessionScreen': () => const CreateSessionScreen(),
    'EditSessionScreen': () => EditSessionScreen(session: session),
    'SessionNotesScreen': () =>
        SessionNotesScreen(session: session, childName: child.name),
    'TherapistChildProfileScreen': () =>
        const TherapistChildProfileScreen(child: child),
    'TherapistHomeScreen': () => const TherapistHomeScreen(),
    'TherapistProfileScreen': () => const TherapistProfileScreen(),
    'ProtectedVideoScreen': () => const ProtectedVideoScreen(videoId: 'video'),
    'SessionHub': () => const SessionHub(),
    'Clinician AI chat': () =>
        const ChatbotScreen(clinical: true, initialChild: child),
    for (final tab in [1, 2, 3])
      'Parent child tab $tab': () =>
          ChildDetailScreen(child: child, initialTab: tab),
  };
  for (final config in [
    (320.0, 1.0),
    (320.0, 2.0),
    (390.0, 2.0),
    (768.0, 2.0),
    (1280.0, 1.0),
  ]) {
    for (final entry in screens.entries) {
      testWidgets('${entry.key} at ${config.$1}px / ${config.$2}x text', (
        tester,
      ) async {
        tester.view.physicalSize = Size(config.$1, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final errors = <FlutterErrorDetails>[];
        final originalErrorHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details);
          originalErrorHandler?.call(details);
        };
        addTearDown(() => FlutterError.onError = originalErrorHandler);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              centreRecentSessionsProvider.overrideWith((ref) async => []),
              parentTodayClockProvider.overrideWith(
                (ref) => Stream.value(DateTime(2026, 10, 22)),
              ),
              apiServiceProvider.overrideWithValue(DesignApi()),
              authProvider.overrideWith(
                () => DesignAuth(
                  guest: entry.key == 'LoginScreen',
                  role: roleFor(entry.key),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(config.$2)),
                child: child!,
              ),
              home: entry.value(),
            ),
          ),
        );
        await tester.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 5),
        );
        // Exercise below-the-fold content, including nested scroll panes.
        for (var pane = 0; pane < 3; pane++) {
          final vertical = find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                (widget.axisDirection == AxisDirection.down ||
                    widget.axisDirection == AxisDirection.up),
          );
          if (pane >= vertical.evaluate().length) break;
          for (var scroll = 0; scroll < 4; scroll++) {
            if (pane >= vertical.evaluate().length) break;
            final target = vertical.at(pane);
            final state = tester.state<ScrollableState>(target);
            if (!state.position.hasContentDimensions ||
                state.position.extentAfter < 1)
              break;
            await tester.drag(target, const Offset(0, -600));
            await tester.pumpAndSettle();
          }
        }
        expect(
          tester.takeException(),
          isNull,
          reason:
              '${entry.key}\n${errors.map((error) => error.toString()).join("\n")}',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  }
}
