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
    var sectionFilter = ref.read(quizSectionFilterProvider);
    if (sectionFilter == null) {
      final dept = ref.read(quizDeptFilterProvider);
      final yearSem = ref.read(quizYearSemFilterProvider);
      final sec = ref.read(quizSecLetterFilterProvider);
      if (dept != null && yearSem != null && sec != null) {
        sectionFilter = SectionKeyHelper.build(
          term: 'spring2026',
          dept: dept,
          yearSem: yearSem,
          section: sec,
        );
      }
    }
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

  Future<void> _moveSection(AdminQuizDoc quiz) async {
    final knownSections = ref.read(knownSectionsProvider);
    final targetKey = await showDialog<String>(
      context: context,
      builder: (_) => _MoveQuizSectionDialog(
        quiz: quiz,
        knownSections: knownSections,
      ),
    );
    if (targetKey == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(adminFirestoreRepositoryProvider).moveQuizSection(
            quiz: quiz,
            targetSectionKey: targetKey,
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Moved "${quiz.subjectName}" to $targetKey.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Move failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final quizzesAsync = ref.watch(quizzesStreamProvider);
    final statusQuizzes = ref.watch(statusFilteredQuizzesProvider);
    final quizzes = ref.watch(filteredQuizzesProvider);
    final filter = ref.watch(quizStatusFilterProvider);
    final sectionFilter = ref.watch(quizSectionFilterProvider);
    final deptFilter = ref.watch(quizDeptFilterProvider);
    final yearSemFilter = ref.watch(quizYearSemFilterProvider);
    final secFilter = ref.watch(quizSecLetterFilterProvider);

    final deptCounts = <String, int>{};
    final semCounts = <String, int>{};
    final secCounts = <String, int>{};
    for (final q in statusQuizzes) {
      final parts = SectionKeyHelper.parseParts(q.sectionKey);
      if (parts == null) continue;
      deptCounts[parts.dept] = (deptCounts[parts.dept] ?? 0) + 1;
      if (deptFilter != null && parts.dept == deptFilter) {
        semCounts[parts.yearSem] = (semCounts[parts.yearSem] ?? 0) + 1;
        if (yearSemFilter != null && parts.yearSem == yearSemFilter) {
          secCounts[parts.section] = (secCounts[parts.section] ?? 0) + 1;
        }
      }
    }

    int indexInOrder(List<String> order, String value) {
      final idx = order.indexOf(value);
      return idx >= 0 ? idx : order.length;
    }

    final depts = deptCounts.keys.toList()
      ..sort((a, b) {
        final cmp = indexInOrder(SectionKeyHelper.departments, a)
            .compareTo(indexInOrder(SectionKeyHelper.departments, b));
        return cmp != 0 ? cmp : a.compareTo(b);
      });
    final sems = semCounts.keys.toList()
      ..sort((a, b) {
        final cmp = indexInOrder(SectionKeyHelper.yearSemesters, a)
            .compareTo(indexInOrder(SectionKeyHelper.yearSemesters, b));
        return cmp != 0 ? cmp : a.compareTo(b);
      });
    final secs = secCounts.keys.toList()..sort();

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
            if (depts.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Department', style: context.textTheme.labelMedium),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      key: const ValueKey<String>('quiz_dept_all'),
                      label: Text('All (${statusQuizzes.length})'),
                      selected: deptFilter == null && sectionFilter == null,
                      onSelected: (_) {
                        ref.read(quizSectionFilterProvider.notifier).state = null;
                        ref.read(quizDeptFilterProvider.notifier).state = null;
                        ref.read(quizYearSemFilterProvider.notifier).state = null;
                        ref.read(quizSecLetterFilterProvider.notifier).state = null;
                      },
                    ),
                    for (final dept in depts) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: ValueKey<String>('quiz_dept_$dept'),
                        label: Text('${dept.toUpperCase()} (${deptCounts[dept]})'),
                        selected: deptFilter == dept,
                        onSelected: (_) {
                          ref.read(quizSectionFilterProvider.notifier).state = null;
                          ref.read(quizDeptFilterProvider.notifier).state = dept;
                          ref.read(quizYearSemFilterProvider.notifier).state = null;
                          ref.read(quizSecLetterFilterProvider.notifier).state = null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (deptFilter != null && sems.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Semester', style: context.textTheme.labelMedium),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      key: const ValueKey<String>('quiz_sem_all'),
                      label: Text('All (${deptCounts[deptFilter] ?? 0})'),
                      selected: yearSemFilter == null,
                      onSelected: (_) {
                        ref.read(quizYearSemFilterProvider.notifier).state = null;
                        ref.read(quizSecLetterFilterProvider.notifier).state = null;
                      },
                    ),
                    for (final sem in sems) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: ValueKey<String>('quiz_sem_$sem'),
                        label: Text('$sem (${semCounts[sem]})'),
                        selected: yearSemFilter == sem,
                        onSelected: (_) {
                          ref.read(quizYearSemFilterProvider.notifier).state = sem;
                          ref.read(quizSecLetterFilterProvider.notifier).state = null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (deptFilter != null && yearSemFilter != null && secs.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Section', style: context.textTheme.labelMedium),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      key: const ValueKey<String>('quiz_sec_all'),
                      label: Text('All (${semCounts[yearSemFilter] ?? 0})'),
                      selected: secFilter == null,
                      onSelected: (_) {
                        ref.read(quizSecLetterFilterProvider.notifier).state = null;
                      },
                    ),
                    for (final sec in secs) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: ValueKey<String>('quiz_sec_$sec'),
                        label: Text('${sec.toUpperCase()} (${secCounts[sec]})'),
                        selected: secFilter == sec,
                        onSelected: (_) {
                          ref.read(quizSecLetterFilterProvider.notifier).state = sec;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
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
                  onMoveSection: quiz.isActive && quiz.isUpcomingAt(DateTime.now())
                      ? () => _moveSection(quiz)
                      : null,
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
    this.onMoveSection,
  });

  final AdminQuizDoc quiz;
  final VoidCallback onEdit;
  final VoidCallback onToggleStatus;
  final VoidCallback onSendPush;
  final VoidCallback onInspectReports;
  final VoidCallback onDelete;
  final VoidCallback? onMoveSection;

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
                      if (fmt.term.isNotEmpty)
                        _Pill(
                          label: fmt.term,
                          bg: fmt.term.toLowerCase() == 'current'
                              ? context.semantic.warningContainer
                              : context.semantic.subtleSurface,
                          fg: fmt.term.toLowerCase() == 'current'
                              ? context.semantic.warning
                              : (context.textTheme.bodySmall?.color ?? Colors.grey),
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
                  const SizedBox(height: 4),
                  Text(
                    quiz.sectionKey,
                    style: context.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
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
                  case 'move':
                    onMoveSection?.call();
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
                if (onMoveSection != null)
                  const PopupMenuItem<String>(
                    value: 'move',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.drive_file_move_outlined, size: 20),
                      title: Text('Move Section'),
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

class _MoveQuizSectionDialog extends StatefulWidget {
  const _MoveQuizSectionDialog({
    required this.quiz,
    required this.knownSections,
  });

  final AdminQuizDoc quiz;
  final List<String> knownSections;

  @override
  State<_MoveQuizSectionDialog> createState() => _MoveQuizSectionDialogState();
}

class _MoveQuizSectionDialogState extends State<_MoveQuizSectionDialog> {
  late final TextEditingController _termController;
  String _dept = 'cse';
  String _yearSem = '2-1';
  String _section = 'a';

  @override
  void initState() {
    super.initState();
    var initialTerm = 'spring2026';
    final parts = widget.quiz.sectionKey.split('_');
    if (parts.length == 4) {
      if (parts[0].isNotEmpty && parts[0] != 'current') {
        initialTerm = parts[0];
      }
      if (SectionKeyHelper.departments.contains(parts[1])) {
        _dept = parts[1];
      }
      if (SectionKeyHelper.yearSemesters.contains(parts[2])) {
        _yearSem = parts[2];
      }
      if (SectionKeyHelper.sections.contains(parts[3])) {
        _section = parts[3];
      }
    }
    _termController = TextEditingController(text: initialTerm);
  }

  @override
  void dispose() {
    _termController.dispose();
    super.dispose();
  }

  String get _targetKey => SectionKeyHelper.build(
        term: _termController.text,
        dept: _dept,
        yearSem: _yearSem,
        section: _section,
      );

  void _applyKey(String key) {
    final parts = key.split('_');
    if (parts.length != 4) return;
    setState(() {
      _termController.text = parts[0];
      if (SectionKeyHelper.departments.contains(parts[1])) _dept = parts[1];
      if (SectionKeyHelper.yearSemesters.contains(parts[2])) {
        _yearSem = parts[2];
      }
      if (SectionKeyHelper.sections.contains(parts[3])) _section = parts[3];
    });
  }

  @override
  Widget build(BuildContext context) {
    final target = _targetKey;
    final canMove = SectionKeyHelper.isValid(target) && target != widget.quiz.sectionKey;
    final candidates = widget.knownSections
        .where((k) => k != widget.quiz.sectionKey)
        .take(8)
        .toList(growable: false);

    return AlertDialog(
      title: const Text('Move Quiz Section'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Current: ${widget.quiz.sectionKey}',
              style: context.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            ),
            if (candidates.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Active sections', style: context.textTheme.labelMedium),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final key in candidates)
                    ChoiceChip(
                      label: Text(SectionKeyHelper.formatDisplay(key).label),
                      selected: target == key,
                      onSelected: (_) => _applyKey(key),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _termController,
                    decoration: const InputDecoration(labelText: 'Term ID'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('move_dept_$_dept'),
                    initialValue: _dept,
                    decoration: const InputDecoration(labelText: 'Dept'),
                    items: [
                      for (final d in SectionKeyHelper.departments)
                        DropdownMenuItem(value: d, child: Text(d.toUpperCase())),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _dept = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('move_ys_$_yearSem'),
                    initialValue: _yearSem,
                    decoration: const InputDecoration(labelText: 'Year-Sem'),
                    items: [
                      for (final ys in SectionKeyHelper.yearSemesters)
                        DropdownMenuItem(value: ys, child: Text(ys)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _yearSem = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('move_sec_$_section'),
                    initialValue: _section,
                    decoration: const InputDecoration(labelText: 'Section'),
                    items: [
                      for (final s in SectionKeyHelper.sections)
                        DropdownMenuItem(value: s, child: Text(s.toUpperCase())),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _section = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Target: $target',
              style: context.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                color: canMove ? context.semantic.success : context.semantic.danger,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: canMove ? () => Navigator.of(context).pop(target) : null,
          child: const Text('Move'),
        ),
      ],
    );
  }
}
