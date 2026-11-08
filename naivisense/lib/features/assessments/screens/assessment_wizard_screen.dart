import 'package:naivisense/shared/widgets/form_draft_guard.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/features/assessments/widget/assessment_navigation.dart';
import 'package:naivisense/features/assessments/widget/assessment_step_header.dart';
import 'package:naivisense/features/assessments/widget/domain_page.dart';
import 'package:naivisense/features/assessments/widget/review_page.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/child.dart';
import '../data/assessment_domains.dart';
import '../providers/assessment_provider.dart';
import 'assessment_result_screen.dart';

class AssessmentWizardScreen extends ConsumerStatefulWidget {
  final ChildModel child;
  final String assessmentType; // initial | monthly | quarterly
  final AssessmentModel? previousAssessment;

  const AssessmentWizardScreen({
    super.key,
    required this.child,
    required this.assessmentType,
    this.previousAssessment,
  });

  @override
  ConsumerState<AssessmentWizardScreen> createState() =>
      _AssessmentWizardScreenState();
}

class _AssessmentWizardScreenState
    extends ConsumerState<AssessmentWizardScreen> {
  final PageController _pageController = PageController();

  final _draft = FormDraftController();
  String get _draftKey =>
      'assessment:${widget.child.id}:${widget.assessmentType}';
  Map<String, dynamic> _captureDraft() => {
    'domains': _domainData,
    'page': _currentPage,
  };
  void _restoreDraft(Map<String, dynamic> data) {
    setState(() {
      final domains = data['domains'] as Map? ?? {};
      for (final key in _domainData.keys) {
        _domainData[key]!
          ..clear()
          ..addAll(Map<String, dynamic>.from(domains[key] as Map? ?? {}));
      }
      _currentPage = (data['page'] as num? ?? 0).toInt().clamp(
        0,
        kAssessmentDomains.length,
      );
    });
    _pageController.jumpToPage(_currentPage);
  }

  int _currentPage = 0;

  /// domain_key -> { item_key -> data }
  final Map<String, Map<String, dynamic>> _domainData = {};

  /// The 15 domain pages, built exactly once. `_currentPage` (via
  /// `setState` in `onPageChanged`/answer callbacks) only needs to update
  /// the step header and the nav bar — no domain page's own content
  /// depends on it. Building this list inline in `build()` instead (as
  /// every other field here used to) would hand `PageView` a fresh, non-
  /// identical `DomainPage` widget for every position on every
  /// navigation; Flutter's element reconciliation only skips re-running
  /// `build()` on a child whose new widget is `identical()` to the old
  /// one, so a fresh list — even though `DomainPage` is a lightweight
  /// `StatelessWidget` — forced a full rebuild of whichever page(s) were
  /// mounted (at minimum the one being navigated away from), cascading
  /// into every item card's own `LayoutBuilder`/`Wrap`/chip layout on a
  /// domain that can have up to 17 items. That synchronous rebuild,
  /// landing on the same frame as `nextPage()`'s animation start, was the
  /// actual cause of the reported stutter — not the 300ms slide itself.
  /// `_domainData`'s per-domain maps are mutated in place (never
  /// replaced), so freezing the `data:` reference here doesn't risk
  /// staleness. `ReviewPage` (the 16th step) is intentionally NOT in this
  /// list — it needs `assessmentSubmitProvider`'s live loading/error
  /// state and is cheap to rebuild (a completion-status grid, not 17
  /// TextEditingControllers), so it stays built inline in `build()`.
  late final List<Widget> _domainPages = kAssessmentDomains.map((domain) {
    return DomainPage(
      key: ValueKey(domain.key),
      domain: domain,
      data: _domainData[domain.key]!,
      onChanged: (key, value) {
        setState(() {
          _domainData[domain.key]![key] = value;
        });
      },
    );
  }).toList();

  @override
  void initState() {
    super.initState();

    // Initialize all domains
    for (final d in kAssessmentDomains) {
      _domainData[d.key] = {};
    }

    // Prefill from latest assessment if available,
    // otherwise from initial assessment.
    final prefill = widget.previousAssessment?.prefillData;

    if (prefill != null) {
      for (final domain in kAssessmentDomains) {
        final value = prefill[domain.key];

        if (value is Map<String, dynamic>) {
          _domainData[domain.key] = Map<String, dynamic>.from(value);
        } else if (value is Map) {
          _domainData[domain.key] = Map<String, dynamic>.from(value);
        }
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goNext() {
    FocusScope.of(context).unfocus();
    if (_currentPage < kAssessmentDomains.length) {
      _pageController.nextPage(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _goPrev() {
    FocusScope.of(context).unfocus();
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _submit() async {
    final payload = {
      "child_id": widget.child.id,
      "assessment": {
        "type": widget.assessmentType,
        "is_complete": true,
        "general_notes": "",
        "domain_data": _domainData,
      },
    };

    final result = await ref
        .read(assessmentSubmitProvider.notifier)
        .submit(payload, widget.child.id);

    if (!mounted || result == null) return;

    _draft.completed = true;
    try {
      await ref.read(apiServiceProvider).delete('/form-drafts/$_draftKey');
    } catch (_) {}
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AssessmentResultScreen(assessment: result, child: widget.child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final state = ref.watch(assessmentSubmitProvider);

    return FormDraftGuard(
      draftKey: _draftKey,
      controller: _draft,
      capture: _captureDraft,
      restore: _restoreDraft,
      child: Scaffold(
        backgroundColor: Colors.white,
        resizeToAvoidBottomInset: true,

        appBar: AppBar(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          title: Text(
            widget.child.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: r.sp(16, tablet: 18, desktop: 20),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        body: Column(
          children: [
            AssessmentStepHeader(
              domain: _currentPage < kAssessmentDomains.length
                  ? kAssessmentDomains[_currentPage]
                  : null,
              currentPage: _currentPage,
              totalDomainPages: kAssessmentDomains.length,
            ),

            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (index) {
                  setState(() => _currentPage = index);
                },
                children: [
                  ..._domainPages,
                  ReviewPage(
                    domainData: _domainData,
                    loading: state.loading,
                    error: state.error,
                    onSubmit: _submit,
                  ),
                ],
              ),
            ),

            SafeArea(
              top: false,
              child: AssessmentNavigation(
                loading: state.loading,
                currentPage: _currentPage,
                totalPages: kAssessmentDomains.length + 1,
                onPrevious: _goPrev,
                onNext: _goNext,
                onSubmit: _submit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
