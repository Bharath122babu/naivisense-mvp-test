import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../data/services/error_handler_service.dart';
import 'app_button.dart';
import 'app_card.dart';
import 'skeleton_widgets.dart';

export 'skeleton_widgets.dart';

/// Standard centered loading indicator with clinical typography.
class LoadingWidget extends StatelessWidget {
  final String message;
  final Widget? skeleton;

  const LoadingWidget({
    super.key,
    this.message = 'Loading...',
    this.skeleton,
  });

  @override
  Widget build(BuildContext context) {
    if (skeleton != null) return skeleton!;

    return _StateContent(
      children: [
        const SizedBox(
          width: 36,
          height: 36,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryBlue),
            semanticsLabel: 'Loading content',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Standardized clinical error widget with accessible semantics and retry handling.
class ErrorWidget extends StatelessWidget {
  final String message;
  final String? title;
  final IconData? icon;
  final VoidCallback? onRetry;
  final String retryLabel;

  const ErrorWidget({
    super.key,
    required this.message,
    this.title,
    this.icon,
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isNetwork = _isNetworkRelated(message);

    final effectiveIcon = icon ??
        (isNetwork
            ? Icons.cloud_off_outlined
            : Icons.error_outline_rounded);

    final effectiveTitle = title ??
        (isNetwork ? 'Connection Issue' : 'Unable to Load Information');

    return _StateContent(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.errorLight,
            borderRadius: AppRadius.borderFull,
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(
            child: Icon(
              effectiveIcon,
              size: AppIconSize.xl,
              color: AppColors.error,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          liveRegion: true,
          child: Column(
            children: [
              Text(
                effectiveTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (onRetry != null) ...[
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: retryLabel,
            icon: Icons.refresh,
            onPressed: onRetry,
          ),
        ],
      ],
    );
  }

  static bool _isNetworkRelated(String msg) {
    final lower = msg.toLowerCase();
    return lower.contains('network') ||
        lower.contains('connection') ||
        lower.contains('offline') ||
        lower.contains('timeout') ||
        lower.contains('server');
  }
}

/// Standardized empty state widget for empty clinical records and dashboard sections.
class EmptyWidget extends StatelessWidget {
  final String message;
  final String? title;
  final IconData? icon;
  final VoidCallback? onAction;
  final String? actionLabel;

  const EmptyWidget({
    super.key,
    required this.message,
    this.title,
    this.icon,
    this.onAction,
    this.actionLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return _StateContent(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: AppColors.primaryBlueLight,
            borderRadius: AppRadius.borderFull,
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(
            child: Icon(
              icon ?? Icons.inbox_outlined,
              size: AppIconSize.xl,
              color: AppColors.primaryBlue,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (title != null) ...[
          Text(
            title!,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        if (onAction != null && actionLabel != null) ...[
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: actionLabel!,
            onPressed: onAction,
          ),
        ],
      ],
    );
  }
}

/// Dedicated, clinical empty-state container with named constructors for
/// standard clinical scenarios (no children, no sessions, no plans, etc.).
class AppEmptyState extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final VoidCallback? onAction;
  final String? actionLabel;
  final IconData? actionIcon;
  final bool compact;

  const AppEmptyState({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    this.iconColor,
    this.iconBackgroundColor,
    this.onAction,
    this.actionLabel,
    this.actionIcon,
    this.compact = false,
  });

  /// Empty state when no children are registered or assigned.
  factory AppEmptyState.noChildren({
    Key? key,
    VoidCallback? onAction,
    String? actionLabel,
    bool compact = false,
  }) {
    return AppEmptyState(
      key: key,
      title: 'No Children Enrolled',
      description:
          'Children enrolled under this account or centre will appear here with active therapy tracks.',
      icon: Icons.child_care_outlined,
      onAction: onAction,
      actionLabel: actionLabel,
      actionIcon: Icons.add,
      compact: compact,
    );
  }

  /// Empty state when no therapy sessions are scheduled for the target date.
  factory AppEmptyState.noSessions({
    Key? key,
    VoidCallback? onAction,
    String? actionLabel,
    bool compact = false,
  }) {
    return AppEmptyState(
      key: key,
      title: 'No Sessions Scheduled',
      description:
          'There are no upcoming therapy sessions scheduled for this period.',
      icon: Icons.event_available_outlined,
      onAction: onAction,
      actionLabel: actionLabel,
      actionIcon: Icons.calendar_today_outlined,
      compact: compact,
    );
  }

  /// Empty state when no care or diet plan is active.
  factory AppEmptyState.noPlans({
    Key? key,
    VoidCallback? onAction,
    String? actionLabel,
    bool compact = false,
  }) {
    return AppEmptyState(
      key: key,
      title: 'No Active Care Plan',
      description:
          'A clinical therapy or diet plan has not yet been assigned for this period.',
      icon: Icons.assignment_outlined,
      onAction: onAction,
      actionLabel: actionLabel,
      actionIcon: Icons.add_chart_outlined,
      compact: compact,
    );
  }

  /// Empty state when there are no alerts or urgent notifications.
  factory AppEmptyState.noAlerts({
    Key? key,
    bool compact = false,
  }) {
    return AppEmptyState(
      key: key,
      title: 'All Clear',
      description: 'There are no active clinical alerts or notifications.',
      icon: Icons.notifications_none_outlined,
      iconColor: AppColors.mintGreen,
      iconBackgroundColor: AppColors.mintLight,
      compact: compact,
    );
  }

  /// Empty state when there are no pending requests or queue items.
  factory AppEmptyState.noPendingRequests({
    Key? key,
    bool compact = false,
  }) {
    return AppEmptyState(
      key: key,
      title: 'Queue is Clear',
      description:
          'All pending approvals, verifications, and clinical requests have been addressed.',
      icon: Icons.task_alt_outlined,
      iconColor: AppColors.mintGreen,
      iconBackgroundColor: AppColors.mintLight,
      compact: compact,
    );
  }

  /// Empty state when no clinical records or assessment history exist.
  factory AppEmptyState.noClinicalHistory({
    Key? key,
    VoidCallback? onAction,
    String? actionLabel,
    bool compact = false,
  }) {
    return AppEmptyState(
      key: key,
      title: 'No Clinical History',
      description:
          'Evaluations, milestone tracking, and therapy session notes will be organized here once recorded.',
      icon: Icons.history_edu_outlined,
      onAction: onAction,
      actionLabel: actionLabel,
      compact: compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveIconColor = iconColor ?? AppColors.primaryBlue;
    final effectiveIconBg = iconBackgroundColor ?? AppColors.primaryBlueLight;

    if (compact) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: AppRadius.borderMd,
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: effectiveIconColor),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (onAction != null && actionLabel != null) ...[
              const SizedBox(width: AppSpacing.xs),
              AppButton(
                label: actionLabel!,
                variant: AppButtonVariant.text,
                dense: true,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      );
    }

    return AppCard(
      variant: AppCardVariant.outlined,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: effectiveIconBg,
                  borderRadius: AppRadius.borderFull,
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: AppIconSize.lg,
                  color: effectiveIconColor,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
              if (onAction != null && actionLabel != null) ...[
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: actionLabel!,
                  icon: actionIcon,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Unified clinical error state presentation handling network, authorization,
/// and backend faults without exposing raw internal error stacks.
class AppErrorState extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  final VoidCallback? onRetry;
  final String retryLabel;
  final bool isNetworkIssue;

  const AppErrorState({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
    this.onRetry,
    this.retryLabel = 'Try Again',
    this.isNetworkIssue = false,
  });

  /// Automatically parses any raw exception through [ErrorHandlerService].
  factory AppErrorState.fromException(
    Object error, {
    Key? key,
    VoidCallback? onRetry,
    String? retryLabel,
  }) {
    final parsed = ErrorHandlerService.handle(error);
    final isNetwork = _isNetwork(parsed);

    if (parsed.statusCode == 401 || parsed.code == 'UNAUTHORIZED') {
      return AppErrorState(
        key: key,
        title: 'Session Expired',
        message: 'Your active session has expired. Please sign in again.',
        icon: Icons.lock_clock_outlined,
        onRetry: onRetry,
        retryLabel: retryLabel ?? 'Sign In Again',
      );
    }

    if (isNetwork) {
      return AppErrorState(
        key: key,
        title: 'Connection Interrupted',
        message:
            'Unable to communicate with the clinic server. Please verify your network connection.',
        icon: Icons.wifi_off_outlined,
        onRetry: onRetry,
        retryLabel: retryLabel ?? 'Reconnect',
        isNetworkIssue: true,
      );
    }

    return AppErrorState(
      key: key,
      title: 'Unable to Complete Request',
      message: parsed.message,
      icon: Icons.error_outline_rounded,
      onRetry: onRetry,
      retryLabel: retryLabel ?? 'Try Again',
    );
  }

  static bool _isNetwork(AppException e) {
    final code = e.code?.toUpperCase() ?? '';
    final msg = e.message.toLowerCase();
    return code == 'NETWORK_ERROR' ||
        code == 'TIMEOUT' ||
        msg.contains('network') ||
        msg.contains('connection') ||
        msg.contains('timeout') ||
        msg.contains('offline');
  }

  @override
  Widget build(BuildContext context) {
    return ErrorWidget(
      title: title,
      message: message,
      icon: icon,
      onRetry: onRetry,
      retryLabel: retryLabel,
    );
  }
}

/// A subtle, non-intrusive offline indicator for persistent network disconnects.
class AppOfflineBanner extends StatelessWidget {
  final VoidCallback? onRetry;

  const AppOfflineBanner({super.key, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.warningLight,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 16,
            color: AppColors.warning,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              'Working offline — recorded entries will synchronize when connected.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF92400E),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}

/// Scrollable wrapper preserving readability across short panes, dialogs, and large text.
class _StateContent extends StatelessWidget {
  final List<Widget> children;
  const _StateContent({required this.children});

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    ),
  );
}
