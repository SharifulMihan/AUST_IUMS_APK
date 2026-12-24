import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/identity/section_key.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../quizzes/domain/shared_quiz.dart';
import '../../quizzes/presentation/shared_quiz_actions.dart';
import '../../shared/domain/models/routine_models.dart';
import '../domain/exam_models.dart';
import 'exam_countdown_card.dart';

class _QuizSheetResult {
  const _QuizSheetResult({
    this.privateQuiz,
    this.shareToSection = false,
    this.subjectName = '',
    this.topic = '',
    this.dateTime,
    this.pinExistingQuiz,
  });

  final ScheduledQuiz? privateQuiz;
  final bool shareToSection;
  final String subjectName;
  final String topic;
  final DateTime? dateTime;
  final ScheduledQuiz? pinExistingQuiz;
}

/// Dedicated screen displaying all upcoming major exams (Midterm & Semester
/// Final), official academic calendar milestones, and both section-shared &
/// private Quiz Countdowns.
class ExamsScreen extends ConsumerWidget {
  const ExamsScreen({super.key});

  Future<void> _openScheduleQuizSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final routine =
        ref.read(routineProvider).valueOrNull ?? const <RoutineClass>[];
    final suggestions = <String>{
      for (final slot in routine)
        slot.courseCode.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim(),
    }.where((c) => c.isNotEmpty).toList()
      ..sort();

    final identity = ref.read(appIdentityProvider);
    final sectionKey = ref.read(sectionKeyProvider);
    final sharedRepo = ref.read(sharedQuizRepositoryProvider);
    final canShare = sharedRepo != null &&
        sectionKey != null &&
        sectionKey.isNotEmpty;
    final sectionDisplayLabel =
        identity != null ? SectionKey.displayLabel(identity) : null;
    final existingQuizzes = ref.read(homeQuizzesProvider);

    final result = await showModalBottomSheet<_QuizSheetResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => _ScheduleQuizSheet(
        courseSuggestions: suggestions,
        canShareWithSection: canShare,
        sectionDisplayLabel: sectionDisplayLabel,
        existingSharedQuizzes: existingQuizzes,
      ),
    );

    if (result == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);

    if (result.pinExistingQuiz != null) {
      await SharedQuizActions.togglePin(context, ref, result.pinExistingQuiz!);
      return;
    }

    final notifService = ref.read(examNotificationServiceProvider);
    final quizzesEnabled = ref.read(notificationPrefsProvider).quizzesEnabled;

    if (result.shareToSection &&
        sharedRepo != null &&
        sectionKey != null &&
        result.dateTime != null) {
      try {
        final granted = await notifService.requestPermission();
        final quizId = await sharedRepo.createSharedQuiz(
          sectionKey: sectionKey,
          subjectName: result.subjectName,
          topic: result.topic,
          dateTime: result.dateTime!,
        );
        await ref
            .read(localQuizPersonalProvider.notifier)
            .recordCreatedQuiz(quizId);
        final sharedState = ref.read(sectionSharedQuizzesProvider);
        if (sharedState.hasError || !sharedState.hasValue) {
          ref.invalidate(sectionSharedQuizzesProvider);
        }
        if (quizzesEnabled) {
          await notifService.showQuizScheduledNotification(
            quizId: quizId,
            subjectName: result.subjectName,
            dateTime: result.dateTime!,
            topic: result.topic,
            isShared: true,
            sectionLabel: sectionDisplayLabel,
          );
        }
        if (context.mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                granted
                    ? 'Shared "${result.subjectName}" with ${sectionDisplayLabel ?? 'your section'}!'
                    : 'Shared "${result.subjectName}". Enable notifications in Android Settings for alerts.',
              ),
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          messenger.showSnackBar(
            SnackBar(content: Text('Could not share quiz: $e')),
          );
        }
      }
      return;
    }

    if (result.privateQuiz != null) {
      final quiz = result.privateQuiz!;
      final granted = await notifService.requestPermission();
      await ref.read(scheduledQuizzesProvider.notifier).addQuiz(quiz);
      if (quizzesEnabled) {
        await notifService.showQuizScheduledNotification(
          quizId: quiz.id,
          subjectName: quiz.subjectName,
          dateTime: quiz.dateTime,
          topic: quiz.topic,
        );
      }
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              granted
                  ? 'Quiz countdown set for ${quiz.subjectName} · Notification sent'
                  : 'Quiz countdown set for ${quiz.subjectName}. Enable notifications in Android Settings for alerts.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final calendar = ref.watch(academicCalendarProvider).valueOrNull ??
        AustAcademicCalendar.defaultCalendar;
    final majorExams = calendar.activeAndUpcomingMajorExams(now);
    final quizzes = ref.watch(homeQuizzesProvider);
    final privateQuizzes = ref.watch(scheduledQuizzesProvider);
    final upcomingQuizzes = quizzes
        .where((q) => q.isUpcomingAt(now))
        .toList(growable: false)
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final pastPrivateQuizzes = privateQuizzes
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
              termLabel: calendar.termLabel,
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
                onDelete: upcomingQuizzes[i].isShared
                    ? null
                    : () => ref
                        .read(scheduledQuizzesProvider.notifier)
                        .removeQuiz(upcomingQuizzes[i].id),
                onTogglePin: upcomingQuizzes[i].isShared
                    ? () => SharedQuizActions.togglePin(
                          context,
                          ref,
                          upcomingQuizzes[i],
                        )
                    : null,
                onHide: upcomingQuizzes[i].isShared
                    ? () => SharedQuizActions.hideWithUndo(
                          context,
                          ref,
                          upcomingQuizzes[i],
                        )
                    : null,
                onReport: upcomingQuizzes[i].isShared &&
                        !upcomingQuizzes[i].isMine
                    ? () => SharedQuizActions.reportQuiz(
                          context,
                          ref,
                          upcomingQuizzes[i],
                        )
                    : null,
                onWithdraw: upcomingQuizzes[i].isShared &&
                        upcomingQuizzes[i].isMine
                    ? () => SharedQuizActions.withdrawForEveryone(
                          context,
                          ref,
                          upcomingQuizzes[i],
                        )
                    : null,
              ),
              if (i < upcomingQuizzes.length - 1)
                const SizedBox(height: AppSpacing.xs),
            ],
          ],
          if (pastPrivateQuizzes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => ref
                    .read(scheduledQuizzesProvider.notifier)
                    .clearExpired(now),
                icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                label: Text('Clear ${pastPrivateQuizzes.length} past quiz(zes)'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),

          // Official Academic Calendar reference
          SectionHeader(title: '${calendar.termLabel} Academic Calendar'),
          const SizedBox(height: AppSpacing.xs),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < calendar.milestones.length; i++) ...[
                  _CalendarMilestoneRow(
                    event: calendar.milestones[i],
                    now: now,
                  ),
                  if (i < calendar.milestones.length - 1) const Divider(),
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
  const _ScheduleQuizSheet({
    required this.courseSuggestions,
    required this.canShareWithSection,
    required this.existingSharedQuizzes,
    this.sectionDisplayLabel,
  });

  final List<String> courseSuggestions;
  final bool canShareWithSection;
  final String? sectionDisplayLabel;
  final List<ScheduledQuiz> existingSharedQuizzes;

  @override
  State<_ScheduleQuizSheet> createState() => _ScheduleQuizSheetState();
}

class _ScheduleQuizSheetState extends State<_ScheduleQuizSheet> {
  final _formKey = GlobalKey<FormState>();
  final _subjectController = TextEditingController();
  final _topicController = TextEditingController();

  late DateTime _selectedDate;
  TimeOfDay _selectedTime = const TimeOfDay(hour: 10, minute: 30);
  late bool _shareWithSection;

  @override
  void initState() {
    super.initState();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _selectedDate = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    // Default to "Share with my section" when available (§6 #4).
    _shareWithSection = widget.canShareWithSection;
    _subjectController.addListener(_onFormChanged);
  }

  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _subjectController
      ..removeListener(_onFormChanged)
      ..dispose();
    _topicController.dispose();
    super.dispose();
  }

  DateTime get _combinedDateTime => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  ScheduledQuiz? get _potentialDuplicate {
    if (!_shareWithSection) return null;
    return QuizListMerger.findPotentialDuplicate(
      subjectName: _subjectController.text,
      dateTime: _combinedDateTime,
      existingShared: widget.existingSharedQuizzes,
    );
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
    final dt = _combinedDateTime;
    if (!dt.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please choose a future date and time for the quiz.'),
        ),
      );
      return;
    }

    final subject = _subjectController.text.trim();
    final topic = _topicController.text.trim();

    if (_shareWithSection && widget.canShareWithSection) {
      Navigator.of(context).pop(
        _QuizSheetResult(
          shareToSection: true,
          subjectName: subject,
          topic: topic,
          dateTime: dt,
        ),
      );
      return;
    }

    final quiz = ScheduledQuiz(
      id: 'quiz_${DateTime.now().microsecondsSinceEpoch}',
      subjectName: subject,
      topic: topic,
      dateTime: dt,
    );
    Navigator.of(context).pop(_QuizSheetResult(privateQuiz: quiz));
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('EEE, d MMM yyyy');
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final duplicate = _potentialDuplicate;
    final semantic = context.semantic;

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

              // Visibility segmented toggle (Share with my section vs Only me)
              SegmentedButton<bool>(
                segments: <ButtonSegment<bool>>[
                  ButtonSegment<bool>(
                    value: true,
                    enabled: widget.canShareWithSection,
                    icon: const Icon(Icons.groups_outlined, size: 18),
                    label: const Text('Share with section'),
                  ),
                  const ButtonSegment<bool>(
                    value: false,
                    icon: Icon(Icons.lock_outline_rounded, size: 18),
                    label: Text('Only me'),
                  ),
                ],
                selected: <bool>{_shareWithSection},
                onSelectionChanged: (selection) {
                  setState(() => _shareWithSection = selection.first);
                },
              ),
              if (_shareWithSection && widget.sectionDisplayLabel != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      Icons.verified_outlined,
                      size: 15,
                      color: context.colors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Target section: ${widget.sectionDisplayLabel} (read-only)',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: context.colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),

              if (duplicate != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: semantic.warningContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: semantic.warning.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: semantic.warning,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          'Already added by a classmate (${duplicate.subjectName}). Pin it instead?',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: semantic.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(
                          _QuizSheetResult(pinExistingQuiz: duplicate),
                        ),
                        child: const Text('Pin'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],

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
                maxLength: 60,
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
              const SizedBox(height: AppSpacing.xs),
              TextFormField(
                controller: _topicController,
                maxLength: 120,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Syllabus / Note (Optional)',
                  hintText: 'e.g. Linked Lists & Trees · Room 7A04',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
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
                icon: Icon(
                  _shareWithSection
                      ? Icons.groups_rounded
                      : Icons.alarm_add_rounded,
                ),
                label: Text(
                  _shareWithSection
                      ? 'Share Quiz with Section'
                      : 'Save Private Quiz',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
