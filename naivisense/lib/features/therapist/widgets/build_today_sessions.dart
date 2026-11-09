import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/screens/edit_session_screen.dart';
import 'package:naivisense/features/therapist/screens/session_notes_screen.dart';
import 'package:naivisense/features/therapist/screens/therapist_child_profile_screen.dart';
import 'package:naivisense/features/therapist/widgets/session_card.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;

class TodaySessions extends ConsumerWidget {
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<List<ChildModel>> children;

  const TodaySessions({
    super.key,
    required this.sessions,
    required this.children,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final responsive = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Remaining sessions today",
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: responsive.sp(20, tablet: 22, desktop: 24),
          ),
        ),

        responsive.gapH(12, tablet: 16, desktop: 20),

        sessions.when(
          loading: () => const sw.LoadingWidget(),

          error: (e, _) => sw.ErrorWidget(
            message: ErrorHandlerService.handle(e).message,
            onRetry: () => ref.invalidate(therapistSessionsProvider),
          ),

          data: (list) {
            final now = DateTime.now();

            final today = list.where((session) {
              final date = session.scheduledAt;

              return date.year == now.year &&
                  date.month == now.month &&
                  date.day == now.day;
            }).toList()..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

            if (today.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No sessions remaining today'),
              );
            }

            final childrenList = children.valueOrNull ?? [];
            final childById = {
              for (final child in childrenList) child.id: child,
            };

            // 1 column mobile, 2 tablet, 3 desktop — same cards as 11a,
            // widened into a real grid rather than one column stretched.
            final columns = responsive.isDesktop
                ? 3
                : responsive.isTablet
                ? 2
                : 1;

            final cards = today.map((session) {
              final child = childById[session.childId];
              final childName = child?.name ?? 'Unknown Child';

              return SessionCard(
                session: session,
                childName: toTitleCase(childName),

                onEdit: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EditSessionScreen(session: session),
                    ),
                  );

                  ref.invalidate(therapistSessionsProvider);
                },

                onNotes: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SessionNotesScreen(
                        session: session,
                        childName: childName,
                      ),
                    ),
                  );

                  ref.invalidate(therapistSessionsProvider);
                },

                onOpenChild: child == null
                    ? null
                    : () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                TherapistChildProfileScreen(child: child),
                          ),
                        );
                      },
              );
            }).toList();

            if (columns == 1) {
              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: cards.length,
                separatorBuilder: (_, _) =>
                    responsive.gapH(8, tablet: 10, desktop: 12),
                itemBuilder: (_, index) => cards[index],
              );
            }

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: cards.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: responsive.h(10, tablet: 12, desktop: 14),
                crossAxisSpacing: responsive.w(10, tablet: 12, desktop: 14),
                mainAxisExtent: responsive.h(150, tablet: 148, desktop: 148),
              ),
              itemBuilder: (_, index) => cards[index],
            );
          },
        ),
      ],
    );
  }
}
