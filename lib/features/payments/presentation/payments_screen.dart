import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/collapsible_section.dart';
import '../../../design/components/hero_metric_card.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/state_views.dart';
import '../../../design/components/status_banner.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_theme.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/payment_models.dart';

enum _PaymentFilter { all, due, paid }

class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  _PaymentFilter _filter = _PaymentFilter.all;
  final Set<String> _expandedSemesters = <String>{};

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(appSessionProvider.select((s) => s.sessionRevision),
        (prev, next) {
      if (prev != next && _expandedSemesters.isNotEmpty) {
        setState(_expandedSemesters.clear);
      }
    });

    final paymentsAsync = ref.watch(paymentsProvider);
    final currencyFmt = NumberFormat('#,##0', 'en_US');
    final semantic = context.semantic;

    return Scaffold(
      appBar: AppBar(title: const Text('Tuition & Payments')),
      body: paymentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          title: 'Could not load payment ledger',
          message: err.toString(),
          onRetry: () => ref.invalidate(paymentsProvider),
          onOpenPortal: () => context.push('/portal'),
        ),
        data: (summary) {
          final filtered = summary.records.where((r) {
            return switch (_filter) {
              _PaymentFilter.all => true,
              _PaymentFilter.due =>
                r.status == PaymentStatus.due ||
                    r.status == PaymentStatus.overdue,
              _PaymentFilter.paid => r.status == PaymentStatus.paid,
            };
          }).toList(growable: false);

          final semesterGroups = PaymentSummary.groupBySemester(filtered);

          return AdaptiveContent(
            maxWidth: 860,
            child: RefreshIndicator(
              onRefresh: () async {
                requestForceRefreshScopes(
                  ref,
                  const <String>[CachedIumsRepository.scopePayments],
                );
                ref.invalidate(paymentsProvider);
                await ref.read(paymentsProvider.future);
              },
              child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xxl,
              ),
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: HeroMetricCard(
                          label: 'Current Due',
                          value: '৳${currencyFmt.format(summary.totalDueBdt)}',
                          subtitle: summary.nextDeadlineLabel != null
                              ? 'Due ${summary.nextDeadlineLabel}'
                              : 'All settled',
                          icon: Icons.schedule_rounded,
                          accentColor: summary.hasDues
                              ? semantic.warning
                              : semantic.success,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: HeroMetricCard(
                          label: 'Total Paid',
                          value:
                              '৳${currencyFmt.format(summary.totalPaidThisYearBdt)}',
                          subtitle: 'Verified receipts',
                          icon: Icons.check_circle_outline_rounded,
                          accentColor: semantic.success,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                if (summary.hasDues) ...[
                  StatusBanner(
                    tone: BannerTone.info,
                    icon: Icons.open_in_browser_rounded,
                    title: 'Pay safely on Official IUMS Portal',
                    subtitle:
                        'Payments are read-only here. Tap to open iums.aust.edu to complete checkout.',
                    onTap: () => context.push('/portal'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _filter == _PaymentFilter.all,
                      onSelected: (_) =>
                          setState(() => _filter = _PaymentFilter.all),
                    ),
                    ChoiceChip(
                      label: const Text('Due'),
                      selected: _filter == _PaymentFilter.due,
                      onSelected: (_) =>
                          setState(() => _filter = _PaymentFilter.due),
                    ),
                    ChoiceChip(
                      label: const Text('Paid'),
                      selected: _filter == _PaymentFilter.paid,
                      onSelected: (_) =>
                          setState(() => _filter = _PaymentFilter.paid),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                SectionHeader(
                  title: 'Transactions by Semester',
                  countLabel: '${filtered.length}',
                ),
                const SizedBox(height: AppSpacing.xs),

                if (semesterGroups.isEmpty)
                  const EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'No matching transactions',
                    message: 'Switch filters to view other payment records.',
                  )
                else
                  for (var g = 0; g < semesterGroups.length; g++) ...[
                    _SemesterTransactionGroup(
                      group: semesterGroups[g],
                      currencyFmt: currencyFmt,
                      expanded: _expandedSemesters
                          .contains(semesterGroups[g].semester),
                      onToggle: () {
                        setState(() {
                          final key = semesterGroups[g].semester;
                          if (_expandedSemesters.contains(key)) {
                            _expandedSemesters.remove(key);
                          } else {
                            _expandedSemesters.add(key);
                          }
                        });
                      },
                    ),
                    if (g < semesterGroups.length - 1)
                      const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            ),
            ),
          );
        },
      ),
    );
  }
}

class _SemesterTransactionGroup extends StatelessWidget {
  const _SemesterTransactionGroup({
    required this.group,
    required this.currencyFmt,
    required this.expanded,
    required this.onToggle,
  });

  final SemesterPaymentGroup group;
  final NumberFormat currencyFmt;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final hasRecords = group.records.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Semester banner header
        Material(
          color: semantic.subtleSurface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: hasRecords ? onToggle : null,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                border: Border.all(color: semantic.cardBorder),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.school_outlined,
                        size: 18,
                        color: context.colors.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              group.semester,
                              style: context.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: context.colors.primary,
                              ),
                            ),
                            Text(
                              '${group.records.length} ${group.records.length == 1 ? 'transaction' : 'transactions'}',
                              style: context.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '৳${currencyFmt.format(group.totalAmountBdt)}',
                            style: AppTheme.tabularNumbersStyle(
                              context.textTheme.titleSmall!.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (group.dueAmountBdt > 0)
                            Text(
                              'Due ৳${currencyFmt.format(group.dueAmountBdt)}',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: semantic.warning,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (hasRecords) ...[
                    const SizedBox(height: AppSpacing.xs),
                    DetailTogglePill(expanded: expanded),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (hasRecords)
          CollapsibleSection(
            expanded: expanded,
            builder: (context) => Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < group.records.length; i++) ...[
                    _PaymentRecordCard(
                      record: group.records[i],
                      currencyFmt: currencyFmt,
                    ),
                    if (i < group.records.length - 1)
                      const SizedBox(height: AppSpacing.xs),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _PaymentRecordCard extends StatelessWidget {
  const _PaymentRecordCard({
    required this.record,
    required this.currencyFmt,
  });

  final PaymentRecord record;
  final NumberFormat currencyFmt;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final (label, fg, bg) = switch (record.status) {
      PaymentStatus.paid => ('Paid', semantic.success, semantic.successContainer),
      PaymentStatus.due => ('Due', semantic.warning, semantic.warningContainer),
      PaymentStatus.overdue => (
          'Overdue',
          semantic.danger,
          semantic.dangerContainer,
        ),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  label,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  record.title,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                '৳${currencyFmt.format(record.amountBdt)}',
                style: AppTheme.tabularNumbersStyle(
                  context.textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            record.status == PaymentStatus.paid
                ? '${record.paidDateLabel ?? record.dueDateLabel} · Receipt ${record.receiptNo ?? record.id}'
                : '${record.dueDateLabel} · Invoice ${record.id}',
            style: context.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
