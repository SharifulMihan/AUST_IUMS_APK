import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../shared/domain/models/payment_models.dart';

enum _PaymentFilter { all, due, paid }

/// Flat Amraust Tuition & Payments screen matching `40-payments` and
/// `41-payments-due` (phone + 2-col tablet).
class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  _PaymentFilter _filter = _PaymentFilter.all;
  final Set<String> _expandedSemesters = <String>{};
  bool _didSeedInitialExpand = false;

  void _toggleSemester(String semester) {
    setState(() {
      if (_expandedSemesters.contains(semester)) {
        _expandedSemesters.remove(semester);
      } else {
        _expandedSemesters.add(semester);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(appSessionProvider.select((s) => s.sessionRevision),
        (prev, next) {
      if (prev != next) {
        setState(() {
          _expandedSemesters.clear();
          _didSeedInitialExpand = false;
        });
      }
    });

    final paymentsAsync = ref.watch(paymentsProvider);
    final currencyFmt = NumberFormat('#,##0', 'en_US');
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        16,
        isLargeTablet ? 14 : 10,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back',
            child: Tooltip(
              message: 'Back',
              child: InkWell(
                onTap: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/more');
                  }
                },
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: AmraustSizes.touchMin,
                  height: AmraustSizes.touchMin,
                  child: Center(
                    child: AmraustIcon('back', size: 24, color: semantic.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Tuition and payments',
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            header,
            Expanded(
              child: paymentsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => ErrorStateView(
                  title: 'Could not load payment ledger',
                  message: err.toString(),
                  onRetry: () => ref.invalidate(paymentsProvider),
                  showOpenPortalAction: true,
                  onOpenPortal: () => context.push('/portal'),
                ),
                data: (summary) {
                  final now = DateTime.now();
                  final filtered = summary.records.where((r) {
                    return switch (_filter) {
                      _PaymentFilter.all => true,
                      _PaymentFilter.due =>
                        r.status == PaymentStatus.due ||
                            r.status == PaymentStatus.overdue,
                      _PaymentFilter.paid => r.status == PaymentStatus.paid,
                    };
                  }).toList(growable: false);

                  final semesterGroups =
                      PaymentSummary.groupBySemester(filtered);

                  if (!_didSeedInitialExpand && semesterGroups.isNotEmpty) {
                    _didSeedInitialExpand = true;
                    _expandedSemesters.add(semesterGroups.first.semester);
                  }

                  final heroCard = summary.hasDues
                      ? _PaymentsDueHero(
                          summary: summary,
                          currencyFmt: currencyFmt,
                          now: now,
                          onPayTap: () => context.push('/portal'),
                        )
                      : _PaymentsSettledHero(
                          summary: summary,
                          currencyFmt: currencyFmt,
                        );

                  final filterRow = Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      AmraustChip(
                        label: 'All',
                        selected: _filter == _PaymentFilter.all,
                        onTap: () =>
                            setState(() => _filter = _PaymentFilter.all),
                      ),
                      AmraustChip(
                        label: 'Due',
                        selected: _filter == _PaymentFilter.due,
                        onTap: () =>
                            setState(() => _filter = _PaymentFilter.due),
                      ),
                      AmraustChip(
                        label: 'Paid',
                        selected: _filter == _PaymentFilter.paid,
                        onTap: () =>
                            setState(() => _filter = _PaymentFilter.paid),
                      ),
                    ],
                  );

                  final paidFooter = summary.hasDues
                      ? Padding(
                          padding: const EdgeInsets.only(top: 24, bottom: 12),
                          child: Text(
                            'Paid so far ৳${currencyFmt.format(summary.totalPaidThisYearBdt)}',
                            textAlign: TextAlign.center,
                            style: AmraustText.style(
                              size: 15.5,
                              weight: FontWeight.w600,
                              height: 1.3,
                              color: semantic.ink,
                            ),
                          ),
                        )
                      : null;

                  final historyList = semesterGroups.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: EmptyStateView(
                            icon: Icons.receipt_long_outlined,
                            title: 'No matching transactions',
                            message:
                                'Switch filters to view other payment records.',
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var g = 0; g < semesterGroups.length; g++)
                              _SemesterPaymentSection(
                                group: semesterGroups[g],
                                currencyFmt: currencyFmt,
                                expanded: _filter != _PaymentFilter.all ||
                                    _expandedSemesters
                                        .contains(semesterGroups[g].semester),
                                firstInColumn: g == 0 && isLargeTablet,
                                showCollapseButton:
                                    _filter == _PaymentFilter.all,
                                onToggle: () => _toggleSemester(
                                  semesterGroups[g].semester,
                                ),
                              ),
                          ],
                        );

                  Future<void> onRefresh() async {
                    requestForceRefreshScopes(
                      ref,
                      const <String>[CachedIumsRepository.scopePayments],
                    );
                    ref.invalidate(paymentsProvider);
                    await ref.read(paymentsProvider.future);
                  }

                  if (isLargeTablet) {
                    return RefreshIndicator(
                      onRefresh: onRefresh,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                          AmraustSpacing.pageSide,
                          4,
                          AmraustSpacing.pageSide,
                          32,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 4,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  heroCard,
                                  const SizedBox(height: 16),
                                  filterRow,
                                  ?paidFooter,
                                ],
                              ),
                            ),
                            const SizedBox(width: 28),
                            Expanded(
                              flex: 6,
                              child: historyList,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: onRefresh,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        4,
                        AmraustSpacing.pageSide,
                        32,
                      ),
                      child: AdaptiveContent(
                        maxWidth: 640,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            heroCard,
                            const SizedBox(height: 14),
                            filterRow,
                            historyList,
                            ?paidFooter,
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentsSettledHero extends StatelessWidget {
  const _PaymentsSettledHero({
    required this.summary,
    required this.currencyFmt,
  });

  final PaymentSummary summary;
  final NumberFormat currencyFmt;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;

    return AmraustCard(
      color: isDark ? semantic.card : semantic.tint,
      radius: AmraustRadii.hero,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'You owe',
                  style: AmraustText.style(
                    size: 16,
                    weight: FontWeight.w600,
                    height: 1.3,
                    color: semantic.ink,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Nothing',
                    style: AmraustText.style(
                      size: 50,
                      weight: FontWeight.w800,
                      height: 1.05,
                      letterSpacing: -1,
                      color: semantic.action,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Paid so far',
                    style: AmraustText.style(
                      size: 15,
                      weight: FontWeight.w400,
                      height: 1.3,
                      color: semantic.inkMuted,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '৳${currencyFmt.format(summary.totalPaidThisYearBdt)}',
                      style: AmraustText.style(
                        size: 22,
                        weight: FontWeight.w800,
                        height: 1.3,
                        color: semantic.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentsDueHero extends StatelessWidget {
  const _PaymentsDueHero({
    required this.summary,
    required this.currencyFmt,
    required this.now,
    required this.onPayTap,
  });

  final PaymentSummary summary;
  final NumberFormat currencyFmt;
  final DateTime now;
  final VoidCallback onPayTap;

  String? _urgencyBadge(PaymentRecord? nextDue) {
    if (nextDue == null) return null;
    if (nextDue.status == PaymentStatus.overdue) return 'Overdue';
    final days = nextDue.daysUntilDue(now);
    if (days == null) return null;
    if (days < 0) return 'Overdue';
    if (days == 0) return 'Due today';
    if (days == 1) return '1 day left';
    if (days <= 7) return '$days days left';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final nextDue = summary.nextDueRecord(now);
    final badge = _urgencyBadge(nextDue);
    final dueSubtitle = nextDue != null
        ? 'Due ${nextDue.dueDateLabel} · ${nextDue.id}'
        : (summary.nextDeadlineLabel != null
            ? 'Due ${summary.nextDeadlineLabel}'
            : null);

    return AmraustCard(
      color: semantic.dangerTint,
      radius: AmraustRadii.hero,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'You owe',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 16,
                    weight: FontWeight.w600,
                    height: 1.3,
                    color: semantic.danger,
                  ),
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  fit: FlexFit.loose,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AmraustHighlighterLabel(label: badge),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '৳${currencyFmt.format(summary.totalDueBdt)}',
              style: AmraustText.style(
                size: 60,
                weight: FontWeight.w800,
                width: 84,
                height: 1.05,
                letterSpacing: -1,
                color: semantic.danger,
              ),
            ),
          ),
          if (nextDue != null) ...[
            const SizedBox(height: 6),
            Text(
              nextDue.title,
              style: AmraustText.style(
                size: 17,
                weight: FontWeight.w700,
                height: 1.3,
                color: semantic.ink,
              ),
            ),
          ],
          if (dueSubtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              dueSubtitle,
              style: AmraustText.style(
                size: 15,
                weight: FontWeight.w500,
                height: 1.4,
                color: semantic.inkMuted,
              ),
            ),
          ],
          const SizedBox(height: 18),
          AmraustButton(
            label: 'Pay on the IUMS website',
            iconName: 'open-link',
            onPressed: onPayTap,
          ),
          const SizedBox(height: 12),
          Text(
            'Amraust only shows your payments. You pay on iums.aust.edu.',
            style: AmraustText.rowSubtitle(color: semantic.ink),
          ),
        ],
      ),
    );
  }
}

class _SemesterPaymentSection extends StatelessWidget {
  const _SemesterPaymentSection({
    required this.group,
    required this.currencyFmt,
    required this.expanded,
    required this.firstInColumn,
    required this.showCollapseButton,
    required this.onToggle,
  });

  final SemesterPaymentGroup group;
  final NumberFormat currencyFmt;
  final bool expanded;
  final bool firstInColumn;
  final bool showCollapseButton;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final count = group.records.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(
            top: firstInColumn ? 0 : AmraustSpacing.sectionTop,
            bottom: AmraustSpacing.sectionBottom,
          ),
          child: InkWell(
            onTap: showCollapseButton && count > 0 ? onToggle : null,
            borderRadius: BorderRadius.circular(AmraustRadii.tile),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      group.semester,
                      style: AmraustText.sectionTitle(color: semantic.ink),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '৳${currencyFmt.format(group.totalAmountBdt)}',
                    style: AmraustText.style(
                      size: 17,
                      weight: FontWeight.w700,
                      height: 1.3,
                      color: semantic.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) ...[
          for (final record in group.records)
            _PaymentRow(record: record, currencyFmt: currencyFmt),
          if (showCollapseButton && count > 0) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: AmraustButton(
                label: 'Hide payments',
                variant: AmraustButtonVariant.text,
                compact: true,
                expanded: false,
                onPressed: onToggle,
              ),
            ),
          ],
        ] else if (showCollapseButton && count > 0) ...[
          const SizedBox(height: 6),
          AmraustButton(
            label: count == 1 ? 'Show 1 payment' : 'Show $count payments',
            iconName: 'chevron-down',
            variant: AmraustButtonVariant.secondary,
            onPressed: onToggle,
          ),
        ],
      ],
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({
    required this.record,
    required this.currencyFmt,
  });

  final PaymentRecord record;
  final NumberFormat currencyFmt;

  (String day, String month) _dateParts() {
    final rawDate = record.status == PaymentStatus.paid
        ? (record.paidDateLabel ?? record.dueDateLabel)
        : record.dueDateLabel;
    final parsed = PaymentRecord.tryParseDate(rawDate);
    if (parsed != null) {
      return ('${parsed.day}', DateFormat('MMM').format(parsed));
    }
    return (record.status == PaymentStatus.paid ? 'Paid' : 'Due', '');
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final (day, month) = _dateParts();
    final isOpen = record.status == PaymentStatus.due ||
        record.status == PaymentStatus.overdue;
    final subtitle = record.status == PaymentStatus.paid
        ? 'Receipt ${record.receiptNo ?? record.id}'
        : 'Due ${record.dueDateLabel} · ${record.id}';

    return AmraustRow(
      padding: const EdgeInsets.symmetric(vertical: AmraustSpacing.rowVertical),
      leading: AmraustLeadTile(
        primaryText: day,
        secondaryText: month,
        backgroundColor: isOpen ? semantic.dangerTint : null,
        foregroundColor: isOpen ? semantic.danger : null,
      ),
      title: record.title,
      subtitle: subtitle,
      trailing: Text(
        '৳${currencyFmt.format(record.amountBdt)}',
        style: AmraustText.style(
          size: 17,
          weight: FontWeight.w700,
          height: 1.3,
          color: isOpen ? semantic.danger : semantic.ink,
        ),
      ),
    );
  }
}
