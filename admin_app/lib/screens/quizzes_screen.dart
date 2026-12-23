import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/admin_models.dart';
import '../providers/admin_providers.dart';
import '../theme/admin_theme.dart';
import 'quiz_editor_sheet.dart';
import 'reports_screen.dart';

class QuizzesScreen extends ConsumerStatefulWidget {
  const QuizzesScreen({super.key});

  @override
  ConsumerState<QuizzesScreen> createState() => _QuizzesScreenState();
}

class _QuizzesScreenState extends ConsumerState<QuizzesScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCreateSheet() async {
    final sectionFilter = ref.read(quizSectionFilterProvider);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => QuizEditorSheet(initialSectionKey: sectionFilter),
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result)),
      );
    }
  }

  Future<void> _openEditSheet(AdminQuizDoc quiz) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => QuizEditorSheet(existingQuiz: quiz),
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result)),
      );
    }
  }

  Future<void> _confirmDelete(AdminQuizDoc quiz) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Quiz Permanently?'),
        content: Text(
          'This will permanently delete "${quiz.subjectName}" from '
          '${SectionKeyHelper.formatDisplay(quiz.sectionKey).label} along with any reports.\n\n'
          'Students who pinned it keep their local copy.',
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
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(adminFirestoreRepositoryProvider).deleteQuizPermanently(
            sectionKey: quiz.sectionKey,
            quizId: quiz.id,
          );
      messenger.showSnackBar(
        SnackBar(content: Text('Deleted "${quiz.subjectName}".')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    }
  }

  Future<void> _toggleStatus(AdminQuizDoc quiz) async {
    final restore = quiz.isWithdrawn;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(adminFirestoreRepositoryProvider).setQuizStatus(
            sectionKey: quiz.sectionKey,
            quizId: quiz.id,
            active: restore,
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            restore
                ? 'Restored "${quiz.subjectName}".'
                : 'Withdrew "${quiz.subjectName}".',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Update failed: $e')));
    }
  }

  Future<void> _sendPush(AdminQuizDoc quiz) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(content: Text('Sending push for "${quiz.subjectName}"...')),
    );
    final msg = await ref.read(adminFirestoreRepositoryProvider).notifySectionForQuiz(
          sectionKey: quiz.sectionKey,
          quizId: quiz.id,
          force: true,
        );
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final quizzesAsync = ref.watch(quizzesStreamProvider);
    final quizzes = ref.watch(filteredQuizzesProvider);
    final filter = ref.watch(quizStatusFilterProvider);
    final sectionFilter = ref.watch(quizSectionFilterProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Quiz'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(quizzesStreamProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search subject, topic, or section...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(quizSearchProvider.notifier).state = '';
                          setState(() {});
                        },
                      ),
              ),
              onChanged: (v) {
                ref.read(quizSearchProvider.notifier).state = v;
                setState(() {});
              },
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in QuizStatusFilter.values) ...[
                    ChoiceChip(
                      label: Text(_filterLabel(f)),
                      selected: filter == f,
                      onSelected: (_) =>
                          ref.read(quizStatusFilterProvider.notifier).state = f,
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            if (sectionFilter != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  avatar: const Icon(Icons.filter_alt_rounded, size: 16),
                  label: Text(SectionKeyHelper.formatDisplay(sectionFilter).label),
                  onDeleted: () =>
                      ref.read(quizSectionFilterProvider.notifier).state = null,
                ),
              ),
            ],
            if (quizzesAsync.hasError) ...[
              const SizedBox(height: 12),
              Card(
                color: context.semantic.dangerContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Error loading quizzes: ${quizzesAsync.error}',
                    style: TextStyle(color: context.semantic.danger, fontSize: 13),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (quizzesAsync.isLoading && quizzes.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (quizzes.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    children: [
                      Icon(
                        Icons.event_note_outlined,
                        size: 36,
                        color: context.textTheme.bodySmall?.color,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No quizzes match these filters.',
                        style: context.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap "Add Quiz" to create a shared quiz for any section.',
                        style: context.textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final quiz in quizzes) ...[
                _QuizCard(
                  quiz: quiz,
                  onEdit: () => _openEditSheet(quiz),
                  onToggleStatus: () => _toggleStatus(quiz),
                  onSendPush: () => _sendPush(quiz),
                  onInspectReports: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => QuizReportsSheet(quiz: quiz),
                  ),
                  onDelete: () => _confirmDelete(quiz),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  static String _filterLabel(QuizStatusFilter f) => switch (f) {
        QuizStatusFilter.upcoming => 'Upcoming',
        QuizStatusFilter.active => 'Active',
        QuizStatusFilter.withdrawn => 'Withdrawn',
        QuizStatusFilter.past => 'Past',
        QuizStatusFilter.all => 'All',
      };
}

class _QuizCard extends StatelessWidget {
  const _QuizCard({
    required this.quiz,
    required this.onEdit,
    required this.onToggleStatus,
    required this.onSendPush,
    required this.onInspectReports,
    required this.onDelete,
  });

  final AdminQuizDoc quiz;
  final VoidCallback onEdit;
  final VoidCallback onToggleStatus;
  final VoidCallback onSendPush;
  final VoidCallback onInspectReports;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final fmt = SectionKeyHelper.formatDisplay(quiz.sectionKey);
    final dateText = DateFormat('EEE, d MMM yyyy · h:mm a').format(quiz.dateTime.toLocal());

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Pill(
                        label: fmt.label,
                        bg: context.semantic.infoContainer,
                        fg: context.semantic.info,
                      ),
                      if (quiz.isWithdrawn)
                        _Pill(
                          label: 'Withdrawn',
                          bg: context.semantic.subtleSurface,
                          fg: context.textTheme.bodySmall?.color ?? Colors.grey,
                        ),
                      if (quiz.reportCount > 0)
                        _Pill(
                          label: quiz.isAutoHidden
                              ? '${quiz.reportCount} reports (auto-hidden)'
                              : '${quiz.reportCount} report${quiz.reportCount == 1 ? '' : 's'}',
                          bg: quiz.isAutoHidden
                              ? context.semantic.dangerContainer
                              : context.semantic.warningContainer,
                          fg: quiz.isAutoHidden
                              ? context.semantic.danger
                              : context.semantic.warning,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(quiz.subjectName, style: context.textTheme.titleMedium),
                  if (quiz.topic.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(quiz.topic, style: context.textTheme.bodySmall),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 14,
                        color: context.textTheme.bodySmall?.color,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          dateText,
                          style: AdminTheme.tabular(context.textTheme.bodySmall!),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'edit':
                    onEdit();
                  case 'toggle':
                    onToggleStatus();
                  case 'push':
                    onSendPush();
                  case 'reports':
                    onInspectReports();
                  case 'delete':
                    onDelete();
                }
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem<String>(
                  value: 'edit',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_outlined, size: 20),
                    title: Text('Edit Quiz'),
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'toggle',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      quiz.isWithdrawn
                          ? Icons.restore_rounded
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    title: Text(quiz.isWithdrawn ? 'Restore Active' : 'Withdraw'),
                  ),
                ),
                if (quiz.isActive)
                  const PopupMenuItem<String>(
                    value: 'push',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.notifications_active_outlined, size: 20),
                      title: Text('Send Section Push'),
                    ),
                  ),
                const PopupMenuItem<String>(
                  value: 'reports',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.flag_outlined, size: 20),
                    title: Text('Inspect Reports'),
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem<String>(
                  value: 'delete',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: ctx.semantic.danger,
                    ),
                    title: Text(
                      'Delete Permanently',
                      style: TextStyle(color: ctx.semantic.danger),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
