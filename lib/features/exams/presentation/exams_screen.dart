import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/routine_models.dart';
import '../domain/exam_models.dart';
import 'exam_countdown_card.dart';

/// Dedicated screen displaying all upcoming major exams (Midterm & Semester
/// Final), official Spring 2026 academic calendar milestones, and a per-account
/// local Quiz Countdown scheduler.
class ExamsScreen extends ConsumerWidget {
  const ExamsScreen({super.key});

  Future<void> _openScheduleQuizSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final routine = ref.read(routineProvider).valueOrNull ?? const <RoutineClass>[];
    final suggestions = <String>{
      for (final slot in routine)
        slot.courseCode.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim(),
    }.where((c) => c.isNotEmpty).toList()
      ..sort();

    final created = await showModalBottomSheet<ScheduledQuiz>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => _ScheduleQuizSheet(courseSuggestions: suggestions),
    );

    if (created != null) {
      await ref.read(scheduledQuizzesProvider.notifier).addQuiz(created);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Quiz countdown set for ${created.subjectName} · Auto reminder 24h before',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final majorExams = AustAcademicCalendar.activeAndUpcomingMajorExams(now);
    final quizzes = ref.watch(scheduledQuizzesProvider);
    final upcomingQuizzes = quizzes
        .where((q) => q.isUpcomingAt(now))
        .toList(growable: false)
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final pastQuizzes = quizzes
        .where((q) => !q.isUpcomingAt(now))
        .toList(growable: false);
    final semantic = context.semantic;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Exams & Quiz Countdown'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openScheduleQuizSheet(context, ref),
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('Schedule Quiz'),
      ),
      body: AdaptiveContent(
        maxWidth: 860,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            96,
          ),
        children: [
          // Major Exams section (Midterm + Semester Final)
          SectionHeader(
            title: 'Upcoming Major Exams',
            countLabel: '${majorExams.length}',
          ),
          const SizedBox(height: AppSpacing.xs),
          for (var i = 0; i < majorExams.length; i++) ...[
            MajorExamCountdownCard(
              exam: majorExams[i],
              showTapHint: false,
            ),
            if (i < majorExams.length - 1) const SizedBox(height: AppSpacing.sm),
          ],
          const SizedBox(height: AppSpacing.lg),

          // Manual Quiz Countdowns (stored locally per student account)
          SectionHeader(
            title: 'Scheduled Quiz Timers',
            countLabel: '${upcomingQuizzes.length}',
            actionLabel: 'Add Quiz',
            onActionTap: () => _openScheduleQuizSheet(context, ref),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (upcomingQuizzes.isEmpty)
            AppCard(
              color: semantic.subtleSurface,
              child: const EmptyStateView(
                icon: Icons.quiz_outlined,
                title: 'No quizzes scheduled yet',
                message:
                    'Tap "Schedule Quiz" to add a subject countdown. Scheduled quizzes automatically appear sorted on your Home screen.',
              ),
            )
          else ...[
            for (var i = 0; i < upcomingQuizzes.length; i++) ...[
              QuizCountdownCard(
                quiz: upcomingQuizzes[i],
                onDelete: () => ref
                    .read(scheduledQuizzesProvider.notifier)
                    .removeQuiz(upcomingQuizzes[i].id),
              ),
              if (i < upcomingQuizzes.length - 1)
                const SizedBox(height: AppSpacing.xs),
            ],
          ],
          if (pastQuizzes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => ref
                    .read(scheduledQuizzesProvider.notifier)
                    .clearExpired(now),
                icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                label: Text('Clear ${pastQuizzes.length} past quiz(zes)'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),

          // Official Spring 2026 Academic Calendar reference
          const SectionHeader(title: 'Spring 2026 Academic Calendar'),
          const SizedBox(height: AppSpacing.xs),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0;
                    i < AustAcademicCalendar.spring2026Milestones.length;
                    i++) ...[
                  _CalendarMilestoneRow(
                    event: AustAcademicCalendar.spring2026Milestones[i],
                    now: now,
                  ),
                  if (i < AustAcademicCalendar.spring2026Milestones.length - 1)
                    const Divider(),
                ],
              ],
            ),
          ),
        ],
        ),
      ),
    );
  }
}

class _CalendarMilestoneRow extends StatelessWidget {
  const _CalendarMilestoneRow({
    required this.event,
    required this.now,
  });

  final AcademicExamEvent event;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final status = event.statusAt(now);
    final (badgeText, fg, bg) = switch (status) {
      ExamStatus.ongoing => (
          'Ongoing',
          semantic.success,
          semantic.successContainer,
        ),
      ExamStatus.upcoming => (
          'In ${event.remainingBeforeStart(now).inDays}d',
          event.isMajorExam ? context.colors.primary : semantic.info,
          event.isMajorExam ? semantic.successContainer : semantic.infoContainer,
        ),
      ExamStatus.completed => (
          'Done',
          context.textTheme.bodySmall?.color ?? Colors.grey,
          semantic.subtleSurface,
        ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      child: Row(
        children: [
          Icon(
            event.isMajorExam
                ? Icons.assignment_turned_in_outlined
                : Icons.event_note_outlined,
            size: 18,
            color: event.isMajorExam
                ? context.colors.primary
                : context.textTheme.bodySmall?.color,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontWeight:
                        event.isMajorExam ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  event.dateRangeLabel,
                  style: context.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              badgeText,
              style: context.textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleQuizSheet extends StatefulWidget {
  const _ScheduleQuizSheet({required this.courseSuggestions});

  final List<String> courseSuggestions;

  @override
  State<_ScheduleQuizSheet> createState() => _ScheduleQuizSheetState();
}

class _ScheduleQuizSheetState extends State<_ScheduleQuizSheet> {
  final _formKey = GlobalKey<FormState>();
  final _subjectController = TextEditingController();
  final _topicController = TextEditingController();

  late DateTime _selectedDate;
  TimeOfDay _selectedTime = const TimeOfDay(hour: 10, minute: 30);

  @override
  void initState() {
    super.initState();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _selectedDate = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _topicController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final dt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );
    if (!dt.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please choose a future date and time for the quiz.'),
        ),
      );
      return;
    }

    final quiz = ScheduledQuiz(
      id: 'quiz_${DateTime.now().microsecondsSinceEpoch}',
      subjectName: _subjectController.text.trim(),
      topic: _topicController.text.trim(),
      dateTime: dt,
    );
    Navigator.of(context).pop(quiz);
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('EEE, d MMM yyyy');
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.lg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Schedule Quiz Countdown',
                style: context.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Set a subject quiz timer. It will appear sorted on your Home screen.',
                style: context.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              if (widget.courseSuggestions.isNotEmpty) ...[
                Text(
                  'Quick Select Subject',
                  style: context.textTheme.labelMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final code in widget.courseSuggestions.take(8))
                      ActionChip(
                        label: Text(code),
                        onPressed: () {
                          _subjectController.text = '$code Quiz';
                          _subjectController.selection =
                              TextSelection.fromPosition(
                            TextPosition(offset: _subjectController.text.length),
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              TextFormField(
                controller: _subjectController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Subject Name',
                  hintText: 'e.g. CSE 2103 Data Structures Quiz 1',
                  prefixIcon: Icon(Icons.menu_book_outlined),
                ),
                validator: (val) {
                  if ((val ?? '').trim().length < 2) {
                    return 'Please enter a subject name.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _topicController,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Syllabus / Note (Optional)',
                  hintText: 'e.g. Linked Lists & Trees · Room 7A04',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_today_rounded, size: 17),
                      label: Text(dateFmt.format(_selectedDate)),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.access_time_rounded, size: 17),
                      label: Text(_selectedTime.format(context)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.alarm_add_rounded),
                label: const Text('Save Quiz Countdown'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
