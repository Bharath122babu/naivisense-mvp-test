import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/state_widgets.dart' as sw;
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/naivi_refresh_indicator.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/payment.dart';
import '../../../data/repositories/payments_repository.dart';
import '../providers/center_head_provider.dart';
import '../providers/payment_provider.dart';
import '../widgets/payment_card.dart';
import '../widgets/payment_table_row.dart';
import '../widgets/payments_filter_bar.dart';
import '../widgets/payments_filter_rail.dart';
import '../widgets/record_payment_form.dart';

/// Direction B — Data Table Admin (the design the user picked from 3
/// mockup directions): a persistent filter rail + real table on desktop,
/// a condensed table under a filter bar on tablet, and a filterable row
/// list on mobile — replacing the old flat, unfiltered card list. Search
/// and the status/type/date filters are all client-side over the
/// already-fetched `paymentsListProvider` list (no new query param),
/// same idiom `ChildrenSection` already uses.
class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  final _updatingIds = <String>{};
  String _query = '';
  String _statusFilter = 'all';
  String _typeFilter = 'all';
  String _datePreset = 'all';

  bool _matchesDate(DateTime createdAt) {
    if (_datePreset == 'all') return true;
    final days = _datePreset == '7d' ? 7 : 30;
    return createdAt.isAfter(DateTime.now().subtract(Duration(days: days)));
  }

  List<PaymentModel> _filter(
    List<PaymentModel> list,
    Map<String, String> parentNames,
    Map<String, String?> childNames, {
    bool ignoreStatus = false,
  }) {
    final q = _query.trim().toLowerCase();

    return list.where((p) {
      if (!ignoreStatus && _statusFilter != 'all' && p.status != _statusFilter)
        return false;
      if (_typeFilter != 'all' && p.type != _typeFilter) return false;
      if (!_matchesDate(p.createdAt)) return false;
      if (q.isEmpty) return true;

      final haystack = [
        parentNames[p.parentId] ?? '',
        childNames[p.childId] ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
  }

  Map<String, int> _statusCounts(
    List<PaymentModel> list,
    Map<String, String> parentNames,
    Map<String, String?> childNames,
  ) {
    final filtered = _filter(list, parentNames, childNames, ignoreStatus: true);
    final counts = <String, int>{'all': filtered.length};
    for (final p in filtered) {
      counts[p.status] = (counts[p.status] ?? 0) + 1;
    }
    return counts;
  }

  Future<void> _updateStatus(String id, String status) async {
    if (!_updatingIds.add(id)) return;
    try {
      if (status == 'refunded') {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: const Text('Record a refund?'),
            content: const Text(
              'This marks the manual record as refunded. '
              'It does not transfer money. Confirm only after the refund has been completed.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Record refund'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
      await ref.read(paymentsRepositoryProvider).updateStatus(id, status);
      if (!mounted) return;
      ref.invalidate(paymentsListProvider);
      ref.invalidate(paymentsSummaryProvider);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Payment status updated')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorHandlerService.handle(e).message)),
        );
    } finally {
      _updatingIds.remove(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final payments = ref.watch(paymentsListProvider);
    final summary = ref.watch(paymentsSummaryProvider);
    final parents = ref.watch(allParentsProvider).valueOrNull ?? [];
    final children = ref.watch(centerChildrenProvider).valueOrNull ?? [];

    final parentNames = {for (final p in parents) p.id: p.name};
    final childNames = <String, String?>{
      for (final c in children) c.id: c.name,
    };

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Text(
          'Payments',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: r.sp(20, tablet: 22, desktop: 24),
          ),
        ),
        actions: r.isMobile
            ? null
            : [
                Padding(
                  padding: EdgeInsets.only(right: r.horizontalPadding),
                  child: FilledButton.icon(
                    onPressed: () => showRecordPaymentDialog(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      shape: RoundedRectangleBorder(
                        borderRadius: r.borderRadius(
                          10,
                          tablet: 10,
                          desktop: 12,
                        ),
                      ),
                    ),
                    icon: Icon(
                      Icons.add,
                      size: r.icon(18, tablet: 19, desktop: 20),
                    ),
                    label: Text(
                      'Record Payment',
                      style: TextStyle(
                        fontSize: r.sp(13, tablet: 13.5, desktop: 14),
                      ),
                    ),
                  ),
                ),
              ],
      ),
      floatingActionButton: r.isMobile
          ? FloatingActionButton.extended(
              onPressed: () => openRecordPaymentPage(context),
              backgroundColor: AppColors.primaryBlue,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text(
                'Record Payment',
                style: TextStyle(color: Colors.white),
              ),
            )
          : null,
      body: NaiviRefreshIndicator(
        onRefresh: () async {
          ref.invalidate(paymentsListProvider);
          ref.invalidate(paymentsSummaryProvider);
          ref.invalidate(allParentsProvider);
          ref.invalidate(centerChildrenProvider);
          await Future.wait(
            [
              ref.read(paymentsListProvider.future),
              ref.read(paymentsSummaryProvider.future),
              ref.read(allParentsProvider.future),
              ref.read(centerChildrenProvider.future),
            ].map(
              (read) => read.then<void>(
                (_) {},
                onError: (Object _, StackTrace _) {},
              ),
            ),
          );
        },
        child: payments.when(
          skipLoadingOnReload: true,
          loading: () => const SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: sw.TableSkeleton(rows: 5),
          ),
          error: (e, _) => sw.AppErrorState.fromException(
            e,
            onRetry: () {
              ref.invalidate(paymentsListProvider);
              ref.invalidate(paymentsSummaryProvider);
            },
          ),
          data: (list) {
            final filtered = _filter(list, parentNames, childNames);
            final counts = _statusCounts(list, parentNames, childNames);

            return r.isDesktop
                ? _buildDesktop(
                    r,
                    summary,
                    list,
                    filtered,
                    counts,
                    parentNames,
                    childNames,
                  )
                : _buildCompact(
                    r,
                    summary,
                    list,
                    filtered,
                    counts,
                    parentNames,
                    childNames,
                  );
          },
        ),
      ),
    );
  }

  Widget _summaryStrip(Responsive r, AsyncValue<Map<String, dynamic>> summary) {
    return summary.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (s) {
        final total = s['count'] ?? 0;
        final pending = ((s['total_pending_paise'] as int? ?? 0) / 100);
        final collected = ((s['total_paid_paise'] as int? ?? 0) / 100);

        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: r.w(14, tablet: 16, desktop: 18),
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$total ',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const TextSpan(text: 'payments'),
                ],
              ),
              style: TextStyle(
                fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
                color: AppColors.textSecondary,
              ),
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '₹${pending.toStringAsFixed(2)} ',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.warning,
                    ),
                  ),
                  const TextSpan(text: 'pending'),
                ],
              ),
              style: TextStyle(
                fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
                color: AppColors.textSecondary,
              ),
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '₹${collected.toStringAsFixed(2)} ',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.mintGreen,
                    ),
                  ),
                  const TextSpan(text: 'collected'),
                ],
              ),
              style: TextStyle(
                fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
                color: AppColors.textSecondary,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _emptyOrList({
    required List<PaymentModel> full,
    required List<PaymentModel> filtered,
    required Widget Function(PaymentModel p) rowBuilder,
    required Widget Function(List<Widget> rows) wrap,
  }) {
    if (full.isEmpty) {
      return const sw.EmptyWidget(
        message: 'No payments yet',
        icon: Icons.receipt_long_outlined,
      );
    }
    if (filtered.isEmpty) {
      return sw.EmptyWidget(
        message: 'No payments match your filters',
        icon: Icons.search_off,
      );
    }
    return wrap(filtered.map(rowBuilder).toList());
  }

  Widget _buildDesktop(
    Responsive r,
    AsyncValue<Map<String, dynamic>> summary,
    List<PaymentModel> full,
    List<PaymentModel> filtered,
    Map<String, int> counts,
    Map<String, String> parentNames,
    Map<String, String?> childNames,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        r.horizontalPadding,
        r.h(16),
        r.horizontalPadding,
        r.h(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PaymentsFilterRail(
            query: _query,
            onQueryChanged: (v) => setState(() => _query = v),
            statusFilter: _statusFilter,
            onStatusChanged: (v) => setState(() => _statusFilter = v),
            typeFilter: _typeFilter,
            onTypeChanged: (v) => setState(() => _typeFilter = v),
            datePreset: _datePreset,
            onDatePresetChanged: (v) => setState(() => _datePreset = v),
            statusCounts: counts,
          ),
          r.gapW(20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _summaryStrip(r, summary),
                r.gapH(14),
                Expanded(
                  child: SingleChildScrollView(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        border: Border.all(color: AppColors.divider),
                        borderRadius: r.borderRadius(16),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: r.symmetricPadding(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 26,
                                  child: _colLabel(r, 'Parent / Child'),
                                ),
                                Expanded(flex: 16, child: _colLabel(r, 'Type')),
                                Expanded(
                                  flex: 13,
                                  child: _colLabel(r, 'Amount'),
                                ),
                                Expanded(
                                  flex: 13,
                                  child: _colLabel(r, 'Status'),
                                ),
                                Expanded(flex: 14, child: _colLabel(r, 'Date')),
                                Expanded(
                                  flex: 18,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: _colLabel(r, 'Actions'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _emptyOrList(
                            full: full,
                            filtered: filtered,
                            rowBuilder: (p) => PaymentTableRow(
                              key: ValueKey(p.id),
                              payment: p,
                              parentName:
                                  parentNames[p.parentId] ?? 'Unknown parent',
                              childName: childNames[p.childId],
                              onMarkPaid: () => _updateStatus(
                                p.id,
                                p.status == 'failed' ? 'pending' : 'paid',
                              ),
                              onMarkFailed: () => _updateStatus(p.id, 'failed'),
                              onRefund: () => _updateStatus(p.id, 'refunded'),
                            ),
                            wrap: (rows) => Column(children: rows),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompact(
    Responsive r,
    AsyncValue<Map<String, dynamic>> summary,
    List<PaymentModel> full,
    List<PaymentModel> filtered,
    Map<String, int> counts,
    Map<String, String> parentNames,
    Map<String, String?> childNames,
  ) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        r.horizontalPadding,
        r.h(14),
        r.horizontalPadding,
        r.verticalPadding + (r.isMobile ? 80 : 8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _summaryStrip(r, summary),
          r.gapH(14),
          PaymentsFilterBar(
            query: _query,
            onQueryChanged: (v) => setState(() => _query = v),
            statusFilter: _statusFilter,
            onStatusChanged: (v) => setState(() => _statusFilter = v),
            typeFilter: _typeFilter,
            onTypeChanged: (v) => setState(() => _typeFilter = v),
            compact: r.isMobile,
          ),
          r.gapH(14),
          if (r.isTablet)
            _emptyOrList(
              full: full,
              filtered: filtered,
              rowBuilder: (p) => PaymentTableRow(
                key: ValueKey(p.id),
                compact: true,
                payment: p,
                parentName: parentNames[p.parentId] ?? 'Unknown parent',
                childName: childNames[p.childId],
                onMarkPaid: () => _updateStatus(
                  p.id,
                  p.status == 'failed' ? 'pending' : 'paid',
                ),
                onMarkFailed: () => _updateStatus(p.id, 'failed'),
                onRefund: () => _updateStatus(p.id, 'refunded'),
              ),
              wrap: (rows) => Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.divider),
                  borderRadius: r.borderRadius(15),
                ),
                padding: EdgeInsets.symmetric(horizontal: r.w(4)),
                child: Column(children: rows),
              ),
            )
          else
            _emptyOrList(
              full: full,
              filtered: filtered,
              rowBuilder: (p) => PaymentCard(
                key: ValueKey(p.id),
                payment: p,
                parentName: parentNames[p.parentId] ?? 'Unknown parent',
                childName: childNames[p.childId],
                onMarkPaid: () => _updateStatus(
                  p.id,
                  p.status == 'failed' ? 'pending' : 'paid',
                ),
                onMarkFailed: () => _updateStatus(p.id, 'failed'),
                onRefund: () => _updateStatus(p.id, 'refunded'),
              ),
              wrap: (rows) => Column(children: rows),
            ),
        ],
      ),
    );
  }

  Widget _colLabel(Responsive r, String text) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: r.sp(10.5),
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondary,
      letterSpacing: .3,
    ),
  );
}
