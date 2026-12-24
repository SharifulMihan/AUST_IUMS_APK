import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/admin_models.dart';
import '../providers/admin_providers.dart';
import '../theme/admin_theme.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quizzesAsync = ref.watch(quizzesStreamProvider);
    final reported = ref.watch(reportedQuizzesProvider);

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(quizzesStreamProvider),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          if (quizzesAsync.isLoading && reported.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (reported.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    Icon(
                      Icons.verified_outlined,
                      size: 38,
                      color: context.semantic.success,
                    ),
                    const SizedBox(height: 10),
                    Text('All clear', style: context.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      'No reported quizzes right now.',
                      style: context.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            )
          else
            for (final quiz in reported) ...[
              _ReportedQuizCard(quiz: quiz),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _ReportedQuizCard extends ConsumerWidget {
  const _ReportedQuizCard({required this.quiz});

  final AdminQuizDoc quiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = SectionKeyHelper.formatDisplay(quiz.sectionKey);
    final when = DateFormat('d MMM yyyy · h:mm a').format(quiz.dateTime.toLocal());

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => QuizReportsSheet(quiz: quiz),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: quiz.isAutoHidden
                          ? context.semantic.dangerContainer
                          : context.semantic.warningContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      quiz.isAutoHidden
                          ? '${quiz.reportCount} reports · Auto-hidden'
                          : '${quiz.reportCount} report${quiz.reportCount == 1 ? '' : 's'}',
                      style: TextStyle(
                        color: quiz.isAutoHidden
                            ? context.semantic.danger
                            : context.semantic.warning,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(fmt.label, style: context.textTheme.bodySmall),
                ],
              ),
              const SizedBox(height: 8),
              Text(quiz.subjectName, style: context.textTheme.titleMedium),
              if (quiz.topic.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(quiz.topic, style: context.textTheme.bodySmall),
              ],
              const SizedBox(height: 4),
              Text(when, style: AdminTheme.tabular(context.textTheme.bodySmall!)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await ref
                              .read(adminFirestoreRepositoryProvider)
                              .clearQuizReports(
                                sectionKey: quiz.sectionKey,
                                quizId: quiz.id,
                              );
                          messenger.showSnackBar(
                            const SnackBar(content: Text('Reports cleared.')),
                          );
                        } catch (e) {
                          messenger.showSnackBar(
                            SnackBar(content: Text('Clear failed: $e')),
                          );
                        }
                      },
                      child: const Text('Clear'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await ref
                              .read(adminFirestoreRepositoryProvider)
                              .setQuizStatus(
                                sectionKey: quiz.sectionKey,
                                quizId: quiz.id,
                                active: quiz.isWithdrawn,
                              );
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                quiz.isWithdrawn ? 'Quiz restored.' : 'Quiz withdrawn.',
                              ),
                            ),
                          );
                        } catch (e) {
                          messenger.showSnackBar(
                            SnackBar(content: Text('Update failed: $e')),
                          );
                        }
                      },
                      child: Text(quiz.isWithdrawn ? 'Restore' : 'Withdraw'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: context.semantic.danger,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Delete Quiz Permanently?'),
                            content: Text(
                              'This will permanently delete "${quiz.subjectName}" and its reports.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: ctx.semantic.danger,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed != true || !context.mounted) return;
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await ref
                              .read(adminFirestoreRepositoryProvider)
                              .deleteQuizPermanently(
                                sectionKey: quiz.sectionKey,
                                quizId: quiz.id,
                              );
                          messenger.showSnackBar(
                            const SnackBar(content: Text('Quiz deleted.')),
                          );
                        } catch (e) {
                          messenger.showSnackBar(
                            SnackBar(content: Text('Delete failed: $e')),
                          );
                        }
                      },
                      child: const Text('Delete'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class QuizReportsSheet extends ConsumerStatefulWidget {
  const QuizReportsSheet({super.key, required this.quiz});

  final AdminQuizDoc quiz;

  @override
  ConsumerState<QuizReportsSheet> createState() => _QuizReportsSheetState();
}

class _QuizReportsSheetState extends ConsumerState<QuizReportsSheet> {
  late Future<List<QuizReportDoc>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(adminFirestoreRepositoryProvider).fetchQuizReports(
          sectionKey: widget.quiz.sectionKey,
          quizId: widget.quiz.id,
        );
  }

  @override
  Widget build(BuildContext context) {
    final quiz = widget.quiz;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Reports: ${quiz.subjectName}', style: context.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            SectionKeyHelper.formatDisplay(quiz.sectionKey).label,
            style: context.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<QuizReportDoc>>(
            future: _future,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.hasError) {
                return Text(
                  'Failed to load reports: ${snap.error}',
                  style: TextStyle(color: ctx.semantic.danger),
                );
              }
              final reports = snap.data ?? const <QuizReportDoc>[];
              if (reports.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No report documents found.',
                    style: ctx.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                );
              }

              final counts = <String, int>{};
              for (final r in reports) {
                counts[r.reasonLabel] = (counts[r.reasonLabel] ?? 0) + 1;
              }

              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final e in counts.entries)
                          Chip(label: Text('${e.key}: ${e.value}')),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final r in reports)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.flag_outlined, size: 18),
                        title: Text(r.reasonLabel),
                        subtitle: Text(
                          r.createdAt != null
                              ? DateFormat('d MMM · h:mm a').format(r.createdAt!.toLocal())
                              : 'Timestamp unavailable',
                          style: ctx.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await ref.read(adminFirestoreRepositoryProvider).clearQuizReports(
                          sectionKey: quiz.sectionKey,
                          quizId: quiz.id,
                        );
                    if (context.mounted) Navigator.of(context).pop();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('All reports cleared.')),
                    );
                  },
                  child: const Text('Clear Reports'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.semantic.danger,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await ref
                        .read(adminFirestoreRepositoryProvider)
                        .deleteQuizPermanently(
                          sectionKey: quiz.sectionKey,
                          quizId: quiz.id,
                        );
                    if (context.mounted) Navigator.of(context).pop();
                    messenger.showSnackBar(
                      SnackBar(content: Text('Deleted "${quiz.subjectName}".')),
                    );
                  },
                  child: const Text('Delete Quiz'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
