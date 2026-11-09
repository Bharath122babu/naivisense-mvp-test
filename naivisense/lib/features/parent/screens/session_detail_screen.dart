import 'package:naivisense/core/utils/appointment_time.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/session.dart';
import '../widget/mood_note.dart';
import '../widget/session_actions.dart';
import '../widget/score_tile.dart';
import '../widget/section_header.dart';

/// Full session-details view for a parent, opened by tapping a row in
/// Child Detail → History → Past sessions. A separate pushed route (not
/// nested inside the History tab's scroll view), so it owns its own
/// Scaffold/scroll and can't collide with the tab's NestedScrollView.
///
/// Shows everything the therapist filled in for this session that the
/// existing `GET /sessions` response already returns — no new API call.
class SessionDetailScreen extends StatelessWidget {
  final SessionModel session;
  final String? therapistName;

  const SessionDetailScreen({
    super.key,
    required this.session,
    this.therapistName,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final notes =
        session.notes ??
        const SessionNotes(
          mood: 'Not recorded',
          attentionScore: null,
          communicationScore: null,
          motorScore: null,
          behaviorScore: null,
          activities: [],
        );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: AppColors.surface,
        title: const Text('Session Details'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: r.horizontalPadding,
            vertical: r.verticalPadding,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: r.maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Tablet/desktop: overview and scores sit side by side
                  // (approved design's "grouped sections"/dashboard
                  // treatment); mobile keeps the already-approved stacked
                  // order, unchanged.
                  if (r.isMobile ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.3) ...[
                    _OverviewCard(
                      session: session,
                      therapistName: therapistName,
                      r: r,
                    ),
                    r.gapH(24),
                    const SectionHeader(
                      title: 'Scores',
                      icon: Icons.show_chart_outlined,
                    ),
                    r.gapH(16),
                    _ScoresGrid(notes: notes, r: r),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _OverviewCard(
                            session: session,
                            therapistName: therapistName,
                            r: r,
                          ),
                        ),
                        r.gapW(24, tablet: 28, desktop: 32),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SectionHeader(
                                title: 'Scores',
                                icon: Icons.show_chart_outlined,
                              ),
                              r.gapH(16),
                              _ScoresGrid(notes: notes, r: r),
                            ],
                          ),
                        ),
                      ],
                    ),

                  if (notes.activities.isNotEmpty) ...[
                    r.gapH(24),
                    const SectionHeader(
                      title: 'Activities performed',
                      icon: Icons.checklist_rtl_outlined,
                    ),
                    r.gapH(16),
                    _ActivityChips(activities: notes.activities, r: r),
                  ],

                  if ((notes.whatWorked ?? '').trim().isNotEmpty ||
                      (notes.whatDidntWork ?? '').trim().isNotEmpty ||
                      (notes.homework ?? '').trim().isNotEmpty) ...[
                    r.gapH(24),
                    const SectionHeader(
                      title: 'Therapist guidance',
                      icon: Icons.feedback_outlined,
                    ),
                    r.gapH(16),
                    _FeedbackCard(notes: notes, r: r),
                  ],

                  if ((notes.observations ?? '').trim().isNotEmpty ||
                      (notes.summary ?? '').trim().isNotEmpty ||
                      (notes.progressLog ?? '').trim().isNotEmpty) ...[
                    r.gapH(24),
                    const SectionHeader(
                      title: 'Session summary',
                      icon: Icons.notes_outlined,
                    ),
                    r.gapH(16),
                    _SummaryCard(notes: notes, r: r),
                  ],

                  if ((notes.tantrums ?? '').trim().isNotEmpty ||
                      (notes.resolutionNotes ?? '').trim().isNotEmpty ||
                      notes.followUpRequired) ...[
                    r.gapH(24),
                    const SectionHeader(
                      title: 'Additional notes',
                      icon: Icons.info_outline,
                    ),
                    r.gapH(16),
                    _AdditionalNotesCard(notes: notes, r: r),
                  ],

                  if (session.notes == null)
                    const Text(
                      'Session summary is pending or has not been published.',
                    ),
                  SessionActions(session: session),
                  r.gapH(24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final SessionModel session;
  final String? therapistName;
  final Responsive r;

  const _OverviewCard({
    required this.session,
    required this.therapistName,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    final notes =
        session.notes ??
        const SessionNotes(
          mood: 'Not recorded',
          attentionScore: null,
          communicationScore: null,
          motorScore: null,
          behaviorScore: null,
          activities: [],
        );

    return Container(
      width: double.infinity,
      padding: r.allPadding(18, tablet: 20, desktop: 24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(16, tablet: 18, desktop: 20),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.typeLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: r.sp(18, tablet: 19, desktop: 21),
                    ),
                  ),
                  r.gapH(4),
                  Text(
                    '${appointmentDate(session.centerScheduledAt ?? session.scheduledAt)} · '
                    '${appointmentTime(session.centerScheduledAt ?? session.scheduledAt)}',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: r.sp(13, tablet: 14, desktop: 15),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              MoodBadge(mood: notes.mood, responsive: r),
            ],
          ),

          r.gapH(16),
          Divider(height: 1, color: AppColors.divider),
          r.gapH(16),

          Wrap(
            spacing: r.w(20),
            runSpacing: r.h(12),
            children: [
              _InfoItem(
                icon: Icons.timelapse_outlined,
                label: 'Duration',
                value: '${session.durationMin} min',
                r: r,
              ),
              _InfoItem(
                icon: session.mode == 'online'
                    ? Icons.videocam_outlined
                    : Icons.location_on_outlined,
                label: 'Mode',
                value: session.mode == 'online' ? 'Online' : 'At the centre',
                r: r,
              ),
              if (therapistName != null && therapistName!.trim().isNotEmpty)
                _InfoItem(
                  icon: Icons.person_outline,
                  label: 'Therapist',
                  value: therapistName!,
                  r: r,
                ),
            ],
          ),

          if (notes.submittedAt != null) ...[
            r.gapH(14),
            Text(
              'Notes added ${AppDateUtils.timeAgo(notes.submittedAt!)}',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: r.sp(11.5),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Responsive r;

  const _InfoItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: AppColors.textSecondary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ScoresGrid extends StatelessWidget {
  final SessionNotes notes;
  final Responsive r;

  const _ScoresGrid({required this.notes, required this.r});

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      ScoreTile(
        title: 'Attention',
        score: notes.attentionScore,
        color: AppColors.primaryBlue,
      ),
      ScoreTile(
        title: 'Communication',
        score: notes.communicationScore,
        color: AppColors.primaryBlue,
      ),
      ScoreTile(
        title: 'Motor Skills',
        score: notes.motorScore,
        color: AppColors.primaryBlue,
      ),
      ScoreTile(
        title: 'Social/Behavior',
        score: notes.behaviorScore,
        color: AppColors.primaryBlue,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
                constraints.maxWidth < 320
            ? 1
            : 2;
        const gap = 12.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }
}

class _ActivityChips extends StatelessWidget {
  final List<String> activities;
  final Responsive r;

  const _ActivityChips({required this.activities, required this.r});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.divider),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < activities.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i == activities.length - 1 ? 0 : 10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Icon(
                      Icons.check,
                      size: 16,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(activities[i])),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  final SessionNotes notes;
  final Responsive r;

  const _FeedbackCard({required this.notes, required this.r});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];

    if ((notes.whatWorked ?? '').trim().isNotEmpty) {
      rows.add(
        NoteRow(
          icon: Icons.check_circle_outline,
          color: AppColors.mintGreen,
          label: 'Helpful approaches',
          text: notes.whatWorked!,
          responsive: r,
        ),
      );
    }
    if ((notes.whatDidntWork ?? '').trim().isNotEmpty) {
      rows.add(
        NoteRow(
          icon: Icons.cancel_outlined,
          color: AppColors.softCoral,
          label: 'Approaches to adjust',
          text: notes.whatDidntWork!,
          responsive: r,
        ),
      );
    }
    if ((notes.homework ?? '').trim().isNotEmpty) {
      rows.add(
        NoteRow(
          icon: Icons.home_outlined,
          color: AppColors.warmYellow,
          label: 'Home practice',
          text: notes.homework!,
          responsive: r,
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) r.gapH(16),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final SessionNotes notes;
  final Responsive r;

  const _SummaryCard({required this.notes, required this.r});

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];

    void addBlock(String label, String? text) {
      if ((text ?? '').trim().isEmpty) return;
      if (blocks.isNotEmpty) blocks.add(r.gapH(14));
      blocks.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
                fontSize: r.sp(12),
              ),
            ),
            r.gapH(4),
            Text(
              text!,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: r.sp(14, tablet: 15, desktop: 16),
                height: 1.5,
              ),
            ),
          ],
        ),
      );
    }

    addBlock('Observations', notes.observations);
    addBlock('Notes', notes.summary);
    addBlock('Progress', notes.progressLog);

    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: blocks,
      ),
    );
  }
}

class _AdditionalNotesCard extends StatelessWidget {
  final SessionNotes notes;
  final Responsive r;

  const _AdditionalNotesCard({required this.notes, required this.r});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];

    if ((notes.tantrums ?? '').trim().isNotEmpty) {
      rows.add(
        NoteRow(
          icon: Icons.psychology_alt_outlined,
          color: AppColors.warmYellow,
          label: 'Behavior Observed',
          text: notes.tantrums!,
          responsive: r,
        ),
      );
    }
    if ((notes.resolutionNotes ?? '').trim().isNotEmpty) {
      rows.add(
        NoteRow(
          icon: Icons.task_alt_outlined,
          color: AppColors.mintGreen,
          label: 'Resolution',
          text: notes.resolutionNotes!,
          responsive: r,
        ),
      );
    }
    if (notes.followUpRequired) {
      rows.add(
        NoteRow(
          icon: Icons.flag_outlined,
          color: AppColors.softCoral,
          label: 'Follow-up',
          text: 'The therapist flagged this session for follow-up.',
          responsive: r,
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) r.gapH(16),
            rows[i],
          ],
        ],
      ),
    );
  }
}
