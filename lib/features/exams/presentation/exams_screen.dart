import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/identity/section_key.dart';
import '../../../app/schedule_sync.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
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

class _CourseOption {
  const _CourseOption({
    required this.code,
    required this.title,
    this.nextClassTime,
  });

  final String code;
  final String title;
  final DateTime? nextClassTime;
}

/// Flat Amraust Exams & Quizzes screen matching `17-exams`, `18-add-quiz`,
/// `19-quiz-duplicate`, `20-quiz-options`, `21-report-quiz`, and
/// `51-empty-quizzes`.
class ExamsScreen extends ConsumerWidget {
  const ExamsScreen({super.key, this.isTab = false});

  final bool isTab;

  List<_CourseOption> _buildCourseOptions(
    List<RoutineClass> routine,
    DateTime now,
  ) {
    final byCode = <String, List<RoutineClass>>{};
    for (final slot in routine) {
      final code =
          slot.courseCode.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
      if (code.isEmpty) continue;
      byCode.putIfAbsent(code, () => <RoutineClass>[]).add(slot);
    }

    final options = <_CourseOption>[];
    final sortedCodes = byCode.keys.toList()..sort();
    for (final code in sortedCodes) {
      final slots = byCode[code]!;
      final title = slots.first.courseTitle.trim().isNotEmpty
          ? slots.first.courseTitle.trim()
          : code;
      options.add(
        _CourseOption(
          code: code,
          title: title,
          nextClassTime: _nextOccurrenceOfSlots(slots, now),
        ),
      );
    }
    return options;
  }

  DateTime? _nextOccurrenceOfSlots(List<RoutineClass> slots, DateTime now) {
    DateTime? best;
    for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
      final candidateDay = DateTime(now.year, now.month, now.day)
          .add(Duration(days: dayOffset));
      final academicDayIndex = (candidateDay.weekday + 1) % 7;
      for (final slot in slots) {
        if (slot.dayIndex != academicDayIndex) continue;
        final hour = slot.startMinutes ~/ 60;
        final minute = slot.startMinutes % 60;
        final dt = DateTime(
          candidateDay.year,
          candidateDay.month,
          candidateDay.day,
          hour,
          minute,
        );
        if (!dt.isAfter(now)) continue;
        if (best == null || dt.isBefore(best)) best = dt;
      }
    }
    return best;
  }

  String _shortSectionPill(String? sectionRaw) {
    final clean = sectionRaw?.trim() ?? '';
    if (clean.isEmpty) return 'Section';
    final letterMatch = RegExp(r'^([A-Za-z0-9]+)').firstMatch(clean);
    if (letterMatch != null) {
      final token = letterMatch.group(1)!;
      if (token.length <= 2) return 'Section $token';
    }
    return 'Section';
  }

  Future<void> _openScheduleQuizSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final now = DateTime.now();
    final routine =
        ref.read(selectedRoutineProvider).valueOrNull ?? const <RoutineClass>[];
    final courseOptions = _buildCourseOptions(routine, now);

    final identity = ref.read(appIdentityProvider);
    final sectionKey = ref.read(sectionKeyProvider);
    final sharedRepo = ref.read(sharedQuizRepositoryProvider);
    final canShare = sharedRepo != null &&
        sectionKey != null &&
        sectionKey.isNotEmpty;
    final sectionDisplayLabel =
        identity != null ? SectionKey.displayLabel(identity) : null;
    final sectionPill = _shortSectionPill(identity?.section);
    final existingQuizzes = ref.read(homeQuizzesProvider);

    final result = await showAmraustSheetOrDialog<_QuizSheetResult>(
      context: context,
      title: 'Add a quiz',
      builder: (_) => _ScheduleQuizSheet(
        courseOptions: courseOptions,
        canShareWithSection: canShare,
        sectionPillLabel: sectionPill,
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
          studentId: identity?.studentId ??
              ref.read(appSessionProvider).studentId ??
              ref.read(appPreferencesProvider)?.lastStudentId,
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
      if (ref.read(appSessionProvider).isDemo) {
        await ref.read(scheduledQuizzesProvider.notifier).addQuiz(quiz);
        if (context.mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'Quiz countdown added for ${quiz.subjectName} (Guest preview).',
              ),
            ),
          );
        }
        return;
      }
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

  void _openQuizOptions(
    BuildContext context,
    WidgetRef ref,
    ScheduledQuiz quiz,
  ) {
    SharedQuizActions.showQuizOptionsDialog(
      context: context,
      quiz: quiz,
      onEdit: !quiz.isShared || quiz.isMine
          ? () => SharedQuizActions.editQuiz(context, ref, quiz)
          : null,
      onDelete: quiz.isShared
          ? null
          : () => ref.read(scheduledQuizzesProvider.notifier).removeQuiz(quiz.id),
      onTogglePin: quiz.isShared
          ? () => SharedQuizActions.togglePin(context, ref, quiz)
          : null,
      onHide: quiz.isShared
          ? () => SharedQuizActions.hideWithUndo(context, ref, quiz)
          : null,
      onReport: quiz.isShared && !quiz.isMine
          ? () => SharedQuizActions.reportQuiz(context, ref, quiz)
          : null,
      onWithdraw: quiz.isShared && quiz.isMine
          ? () => SharedQuizActions.withdrawForEveryone(context, ref, quiz)
          : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final calendar = ref.watch(academicCalendarProvider).valueOrNull ??
        AcademicCalendar.empty;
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
    final identity = ref.watch(appIdentityProvider);
    final sectionShort = _shortSectionPill(identity?.section);
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        isTab ? AmraustSpacing.pageSide : 10,
        isLargeTablet ? 16 : 6,
        16,
        4,
      ),
      child: Row(
        children: [
          if (!isTab) ...[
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
          ],
          Expanded(
            child: Text(
              'Exams and quizzes',
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    // Pure empty screen when there are neither quizzes nor calendar events.
    if (upcomingQuizzes.isEmpty &&
        majorExams.isEmpty &&
        calendar.milestones.isEmpty) {
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              header,
              if (calendar.events.isEmpty && !ref.watch(academicCalendarProvider).isLoading)
                TextButton(onPressed: () => syncSchedules(context, ref), child: const Text('Connect to download the calendar')),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, 20, 28, 96),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: _EmptyQuizzesBlock(
                        sectionHint: identity?.section.trim().isNotEmpty == true
                            ? 'Heard about one in class? Add it and everyone in $sectionShort gets the countdown.'
                            : 'Heard about one in class? Add it to start a countdown on your Home screen.',
                        onAdd: () => _openScheduleQuizSheet(context, ref),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final quizSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(
          title: 'Quizzes', topPadding: 0, horizontalPadding: 0,
        ),
        if (upcomingQuizzes.isEmpty)
          AmraustCard(
            color: semantic.card,
            radius: AmraustRadii.hero,
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.all(12),
            child: _EmptyQuizzesBlock(
              compact: true,
              sectionHint: identity?.section.trim().isNotEmpty == true
                  ? 'Heard about one in class? Add it and everyone in $sectionShort gets the countdown.'
                  : 'Heard about one in class? Add it to start a countdown on your Home screen.',
              onAdd: () => _openScheduleQuizSheet(context, ref),
            ),
          )
        else ...[
          for (var i = 0; i < upcomingQuizzes.length; i++) ...[
            QuizCountdownCard(
              quiz: upcomingQuizzes[i],
              isHero: i == 0,
              onOptionsTap: () =>
                  _openQuizOptions(context, ref, upcomingQuizzes[i]),
            ),
            if (i < upcomingQuizzes.length - 1)
              const SizedBox(height: 7),
          ],
        ],
        if (pastPrivateQuizzes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: AmraustButton(
              label: 'Clear ${pastPrivateQuizzes.length} past quiz(zes)',
              variant: AmraustButtonVariant.text,
              compact: true,
              expanded: false,
              onPressed: () => ref
                  .read(scheduledQuizzesProvider.notifier)
                  .clearExpired(now),
            ),
          ),
        ],
      ],
    );

    final majorExamRow = majorExams.isEmpty
        ? const SizedBox.shrink()
        : (majorExams.length == 1
            ? MajorExamCountdownCard(
                exam: majorExams.first,
                termLabel: calendar.termLabel,
                compact: true,
                showTapHint: false,
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 250) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < majorExams.length; i++) ...[
                          MajorExamCountdownCard(
                            exam: majorExams[i],
                            termLabel: calendar.termLabel,
                            compact: true,
                            showTapHint: false,
                          ),
                          if (i < majorExams.length - 1)
                            const SizedBox(height: AmraustSpacing.betweenCards),
                        ],
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: MajorExamCountdownCard(
                            exam: majorExams[0],
                            termLabel: calendar.termLabel,
                            compact: true,
                            showTapHint: false,
                          ),
                        ),
                        const SizedBox(width: AmraustSpacing.betweenCards),
                        Expanded(
                          child: MajorExamCountdownCard(
                            exam: majorExams[1],
                            termLabel: calendar.termLabel,
                            compact: true,
                            showTapHint: false,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ));

    final calendarSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmraustSectionTitle(
          title: '${calendar.termLabel} calendar',
          topPadding: isLargeTablet ? 0 : 10,
          horizontalPadding: 0,
        ),
        for (final event in calendar.milestones)
          _CalendarMilestoneRow(event: event, now: now),
      ],
    );

    return Scaffold(
      floatingActionButton: upcomingQuizzes.isEmpty
          ? null
          : AmraustButton(
              label: 'Add quiz',
              iconName: 'plus',
              compact: true,
              expanded: false,
              onPressed: () => _openScheduleQuizSheet(context, ref),
            ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            header,
            if (calendar.events.isEmpty && !ref.watch(academicCalendarProvider).isLoading)
              TextButton(onPressed: () => syncSchedules(context, ref), child: const Text('Connect to download the calendar')),
            Expanded(
              child: isLargeTablet
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        4,
                        AmraustSpacing.pageSide,
                        82,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                quizSection,
                                if (majorExams.isNotEmpty) ...[
                                  const AmraustSectionTitle(
                                    title: 'Exams', topPadding: 10, horizontalPadding: 0,
                                  ),
                                  majorExamRow,
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 28),
                          Expanded(child: calendarSection),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        4,
                        AmraustSpacing.pageSide,
                        82,
                      ),
                      child: AdaptiveContent(
                        maxWidth: 640,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            quizSection,
                            if (majorExams.isNotEmpty) ...[
                              const AmraustSectionTitle(
                                title: 'Exams', topPadding: 10, horizontalPadding: 0,
                              ),
                              majorExamRow,
                            ],
                            calendarSection,
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyQuizzesBlock extends StatelessWidget {
  const _EmptyQuizzesBlock({
    required this.sectionHint,
    required this.onAdd,
    this.compact = false,
  });

  final String sectionHint;
  final VoidCallback onAdd;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: compact ? 38 : 76,
          height: compact ? 38 : 76,
          decoration: BoxDecoration(
            color: isDark && compact ? semantic.raisedTile : semantic.tint,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: AmraustIcon(
            'timer',
            size: compact ? 20 : 38,
            color: semantic.action,
          ),
        ),
        SizedBox(height: compact ? 7 : 20),
        Text(
          'No quizzes yet',
          style: AmraustText.style(
            size: compact ? 18 : 30,
            weight: FontWeight.w700,
            height: 1.12,
            color: semantic.ink,
          ),
        ),
        SizedBox(height: compact ? 4 : 8),
        Text(
          sectionHint,
          style: AmraustText.style(
            size: compact ? 13.5 : 17.5,
            weight: FontWeight.w400,
            height: 1.42,
            color: semantic.inkMuted,
          ),
        ),
        SizedBox(height: compact ? 8 : 22),
        AmraustButton(
          label: 'Add a quiz',
          iconName: 'plus',
          compact: compact,
          onPressed: onAdd,
        ),
      ],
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

  String _subtitle() {
    final sameDay = event.startDate.year == event.endDate.year &&
        event.startDate.month == event.endDate.month &&
        event.startDate.day == event.endDate.day;
    if (sameDay) {
      if (event.title.toLowerCase().contains('result')) return 'By this date';
      return DateFormat('EEEE').format(event.startDate);
    }
    final endLabel = DateFormat('d MMMM').format(event.endDate);
    if (event.details.contains('working days')) {
      final match = RegExp(r'\d+\s+working days').firstMatch(event.details);
      if (match != null) return 'Until $endLabel · ${match.group(0)}';
    }
    return 'Until $endLabel';
  }

  @override
  Widget build(BuildContext context) {
    final status = event.statusAt(now);
    final isDone = status == ExamStatus.completed;
    final day = event.startDate.day.toString();
    final month = DateFormat('MMM').format(event.startDate);

    return Opacity(
      opacity: isDone ? 0.55 : 1.0,
      child: AmraustRow(
        padding: const EdgeInsets.symmetric(vertical: 4),
        leading: AmraustLeadTile(
          primaryText: day,
          width: 48,
          height: 42,
          secondaryText: month,
          highlighted: status == ExamStatus.ongoing,
          muted: isDone,
        ),
        title: event.title,
        subtitle: _subtitle(),
      ),
    );
  }
}

class _ScheduleQuizSheet extends StatefulWidget {
  const _ScheduleQuizSheet({
    required this.courseOptions,
    required this.canShareWithSection,
    required this.sectionPillLabel,
    required this.existingSharedQuizzes,
    this.sectionDisplayLabel,
  });

  final List<_CourseOption> courseOptions;
  final bool canShareWithSection;
  final String sectionPillLabel;
  final String? sectionDisplayLabel;
  final List<ScheduledQuiz> existingSharedQuizzes;

  @override
  State<_ScheduleQuizSheet> createState() => _ScheduleQuizSheetState();
}

class _ScheduleQuizSheetState extends State<_ScheduleQuizSheet> {
  final _subjectController = TextEditingController();
  final _topicController = TextEditingController();

  String? _selectedCode; // null means "Other"
  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  String? _whenHelper;
  late bool _shareWithSection;
  String? _subjectError;

  @override
  void initState() {
    super.initState();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _selectedDate = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    _selectedTime = const TimeOfDay(hour: 10, minute: 30);
    _shareWithSection = widget.canShareWithSection;

    if (widget.courseOptions.isNotEmpty) {
      _selectCourse(widget.courseOptions.first, notify: false);
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _topicController.dispose();
    super.dispose();
  }

  void _selectCourse(_CourseOption? option, {bool notify = true}) {
    void apply() {
      _subjectError = null;
      if (option == null) {
        _selectedCode = null;
        _whenHelper = null;
      } else {
        _selectedCode = option.code;
        _subjectController.text = option.title;
        if (option.nextClassTime != null) {
          final dt = option.nextClassTime!;
          _selectedDate = DateTime(dt.year, dt.month, dt.day);
          _selectedTime = TimeOfDay(hour: dt.hour, minute: dt.minute);
          _whenHelper = 'Your next ${option.title} class';
        } else {
          _whenHelper = null;
        }
      }
    }

    if (notify) {
      setState(apply);
    } else {
      apply();
    }
  }

  DateTime get _combinedDateTime => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  _CourseOption? get _selectedCourseOption {
    final code = _selectedCode;
    if (code == null) return null;
    for (final option in widget.courseOptions) {
      if (option.code == code) return option;
    }
    return null;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _selectedDate.isBefore(today) ? today : _selectedDate;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (pickedDate == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
      );
      _whenHelper = null;
    });
  }

  Future<void> _pickTime() async {
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (pickedTime == null || !mounted) return;
    setState(() {
      _selectedTime = pickedTime;
      _whenHelper = null;
    });
  }

  void _applyDatePreset(DateTime targetDate, {TimeOfDay? time, String? helper}) {
    setState(() {
      _selectedDate = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
      );
      if (time != null) _selectedTime = time;
      _whenHelper = helper;
    });
  }

  Future<void> _submit() async {
    final subject = _subjectController.text.trim();
    if (subject.length < 2) {
      setState(() => _subjectError = 'Please enter a subject name.');
      return;
    }

    final dt = _combinedDateTime;
    if (!dt.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please choose a future date and time for the quiz.'),
        ),
      );
      return;
    }

    final topic = _topicController.text.trim();
    if (_shareWithSection && widget.canShareWithSection) {
      final duplicate = QuizListMerger.findPotentialDuplicate(
        subjectName: subject,
        dateTime: dt,
        existingShared: widget.existingSharedQuizzes,
      );
      if (duplicate != null) {
        final action = await _showDuplicateSheet(context, duplicate);
        if (!mounted || action == null) return;
        if (action == _DuplicateAction.pinExisting) {
          Navigator.of(context).pop(
            _QuizSheetResult(pinExistingQuiz: duplicate),
          );
          return;
        }
      }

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

  Future<_DuplicateAction?> _showDuplicateSheet(
    BuildContext context,
    ScheduledQuiz duplicate,
  ) {
    final (value, unit) = SharedQuizActions.countdownParts(
      duplicate,
      DateTime.now(),
    );
    final dateFmt = DateFormat('EEE d MMM, h:mm a');
    return showAmraustSheetOrDialog<_DuplicateAction>(
      context: context,
      title: 'Your section already has this quiz',
      builder: (ctx) {
        final semantic = ctx.semantic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'A classmate added it. Pin theirs so everyone follows the same one.',
              style: AmraustText.body(color: semantic.inkMuted),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: semantic.highlight,
                borderRadius: BorderRadius.circular(AmraustRadii.hero),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 60,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            value,
                            style: AmraustText.style(
                              size: 48,
                              weight: FontWeight.w800,
                              width: 86,
                              height: 0.9,
                              color: semantic.onHighlight,
                            ),
                          ),
                        ),
                        Text(
                          unit,
                          style: AmraustText.style(
                            size: 15,
                            weight: FontWeight.w700,
                            height: 1.2,
                            color: semantic.onHighlight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          duplicate.subjectName,
                          style: AmraustText.style(
                            size: 18.5,
                            weight: FontWeight.w700,
                            height: 1.2,
                            color: semantic.onHighlight,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dateFmt.format(duplicate.dateTime),
                          style: AmraustText.style(
                            size: 15,
                            weight: FontWeight.w500,
                            height: 1.35,
                            color: semantic.onHighlight,
                          ),
                        ),
                        if (duplicate.topic.trim().isNotEmpty)
                          Text(
                            duplicate.topic.trim(),
                            style: AmraustText.style(
                              size: 15,
                              weight: FontWeight.w500,
                              height: 1.35,
                              color: semantic.onHighlight,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            AmraustButton(
              label: 'Pin the existing quiz',
              iconName: 'pin',
              onPressed: () =>
                  Navigator.of(ctx).pop(_DuplicateAction.pinExisting),
            ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Add mine anyway',
              variant: AmraustButtonVariant.text,
              onPressed: () => Navigator.of(ctx).pop(_DuplicateAction.addAnyway),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final inThreeDays = today.add(const Duration(days: 3));
    final nextWeek = today.add(const Duration(days: 7));
    final selectedCourse = _selectedCourseOption;
    final nextClassDt = selectedCourse?.nextClassTime;
    final dateButtonLabel = DateFormat('EEE, d MMM').format(_selectedDate);
    final timeButtonLabel = DateFormat('h:mm a').format(_combinedDateTime);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.courseOptions.isNotEmpty) ...[
          Text(
            'Course',
            style: AmraustText.style(
              size: 15,
              weight: FontWeight.w600,
              height: 1.3,
              color: semantic.ink,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in widget.courseOptions.take(8))
                AmraustChip(
                  label: option.code,
                  selected: _selectedCode == option.code,
                  onDarkSurface: isDark,
                  onTap: () => _selectCourse(option),
                ),
              AmraustChip(
                label: 'Other',
                selected: _selectedCode == null,
                onDarkSurface: isDark,
                onTap: () => _selectCourse(null),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        AmraustTextField(
          key: const Key('quiz_subject_field'),
          label: 'Subject',
          controller: _subjectController,
          hintText: 'e.g. Digital Logic Design or EEE 1241',
          helperText: 'You can edit this name to anything you prefer',
          errorText: _subjectError,
          maxLength: 60,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_subjectError != null) setState(() => _subjectError = null);
          },
        ),
        const SizedBox(height: 14),
        Text(
          'Date & time',
          style: AmraustText.style(
            size: 15,
            weight: FontWeight.w600,
            height: 1.3,
            color: semantic.ink,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _QuizPickerButton(
                key: const Key('quiz_date_picker_button'),
                iconName: 'routine-calendar',
                label: 'Date',
                value: dateButtonLabel,
                onDarkSurface: isDark,
                onTap: _pickDate,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuizPickerButton(
                key: const Key('quiz_time_picker_button'),
                iconName: 'timer',
                label: 'Time',
                value: timeButtonLabel,
                onDarkSurface: isDark,
                onTap: _pickTime,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (nextClassDt != null)
              _QuickDatePresetChip(
                label: 'Next class',
                selected: _isSameDay(_selectedDate, nextClassDt) &&
                    _selectedTime.hour == nextClassDt.hour &&
                    _selectedTime.minute == nextClassDt.minute,
                onDarkSurface: isDark,
                onTap: () => _applyDatePreset(
                  nextClassDt,
                  time: TimeOfDay(
                    hour: nextClassDt.hour,
                    minute: nextClassDt.minute,
                  ),
                  helper: 'Auto-filled from your next ${selectedCourse!.title} class',
                ),
              ),
            _QuickDatePresetChip(
              label: 'Tomorrow',
              selected: _isSameDay(_selectedDate, tomorrow),
              onDarkSurface: isDark,
              onTap: () => _applyDatePreset(tomorrow),
            ),
            _QuickDatePresetChip(
              label: 'In 3 days',
              selected: _isSameDay(_selectedDate, inThreeDays),
              onDarkSurface: isDark,
              onTap: () => _applyDatePreset(inThreeDays),
            ),
            _QuickDatePresetChip(
              label: 'Next week',
              selected: _isSameDay(_selectedDate, nextWeek),
              onDarkSurface: isDark,
              onTap: () => _applyDatePreset(nextWeek),
            ),
          ],
        ),
        if (_whenHelper != null) ...[
          const SizedBox(height: 6),
          Text(
            _whenHelper!,
            style: AmraustText.rowSubtitle(color: semantic.inkMuted),
          ),
        ],
        const SizedBox(height: 16),
        AmraustTextField(
          label: 'Syllabus or note',
          controller: _topicController,
          hintText: 'Topics, room, marks',
          maxLength: 120,
          textInputAction: TextInputAction.done,
        ),
        const SizedBox(height: 14),
        Text(
          'Who sees it',
          style: AmraustText.style(
            size: 15,
            weight: FontWeight.w600,
            height: 1.3,
            color: semantic.ink,
          ),
        ),
        const SizedBox(height: 8),
        Opacity(
          opacity: widget.canShareWithSection ? 1.0 : 0.72,
          child: AmraustTwoWaySwitch(
            firstLabel: widget.sectionPillLabel,
            firstIconName: 'users',
            secondLabel: 'Only me',
            secondIconName: 'lock',
            selectedIndex: _shareWithSection ? 0 : 1,
            onDarkSurface: isDark,
            onChanged: (idx) {
              if (idx == 0 && !widget.canShareWithSection) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Section sharing requires a signed-in live IUMS profile.',
                    ),
                  ),
                );
                return;
              }
              setState(() => _shareWithSection = idx == 0);
            },
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _shareWithSection && widget.canShareWithSection
              ? 'Everyone in ${widget.sectionDisplayLabel ?? 'your section'} gets it on Home, with a reminder the day before.'
              : 'Saved only on this device. No one else sees it.',
          style: AmraustText.rowSubtitle(color: semantic.inkMuted),
        ),
        const SizedBox(height: 20),
        AmraustButton(
          label: _shareWithSection && widget.canShareWithSection
              ? 'Share with section'
              : 'Save quiz',
          onPressed: _submit,
        ),
      ],
    );
  }
}

class _QuizPickerButton extends StatelessWidget {
  const _QuizPickerButton({
    required this.iconName,
    required this.label,
    required this.value,
    required this.onDarkSurface,
    required this.onTap,
    super.key,
  });

  final String iconName;
  final String label;
  final String value;
  final bool onDarkSurface;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AmraustRadii.field),
      side: BorderSide(
        color: semantic.action.withValues(alpha: onDarkSurface ? 0.28 : 0.25),
        width: 1.2,
      ),
    );

    return Semantics(
      button: true,
      label: '$label: $value. Tap to change.',
      child: Material(
        color: onDarkSurface ? semantic.raisedTile : semantic.tint,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: semantic.fill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: AmraustIcon(
                    iconName,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AmraustText.style(
                          size: 12,
                          weight: FontWeight.w600,
                          height: 1.15,
                          color: semantic.action,
                        ),
                      ),
                      const SizedBox(height: 1),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          value,
                          maxLines: 1,
                          style: AmraustText.style(
                            size: 15.5,
                            weight: FontWeight.w700,
                            height: 1.2,
                            color: semantic.ink,
                          ).copyWith(
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickDatePresetChip extends StatelessWidget {
  const _QuickDatePresetChip({
    required this.label,
    required this.selected,
    required this.onDarkSurface,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool onDarkSurface;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final bg = selected
        ? semantic.fill
        : (onDarkSurface ? semantic.raisedTile : semantic.tint);
    final fg = selected ? Colors.white : semantic.action;
    final radius = BorderRadius.circular(AmraustRadii.pill);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: bg,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              label,
              maxLines: 1,
              style: AmraustText.style(
                size: 13,
                weight: FontWeight.w600,
                height: 1.2,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _DuplicateAction { pinExisting, addAnyway }
