import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../quizzes/presentation/shared_quiz_actions.dart';
import '../domain/exam_models.dart';

/// Flat Amraust countdown card for an upcoming or ongoing major AUST exam
/// (Midterm / Semester Final).
class MajorExamCountdownCard extends StatefulWidget {
  const MajorExamCountdownCard({
    required this.exam,
    super.key,
    this.termLabel,
    this.onTap,
    this.showTapHint = true,
    this.compact = false,
  });

  final AcademicExamEvent exam;
  final String? termLabel;
  final VoidCallback? onTap;
  final bool showTapHint;
  final bool compact;

  @override
  State<MajorExamCountdownCard> createState() => _MajorExamCountdownCardState();
}

class _MajorExamCountdownCardState extends State<MajorExamCountdownCard> {
  late DateTime _now;
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _tickTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  String _compactRangeLabel(AcademicExamEvent exam) {
    final startFmt = DateFormat('d MMM');
    final endFmt = DateFormat('d MMM');
    if (exam.startDate.year == exam.endDate.year &&
        exam.startDate.month == exam.endDate.month &&
        exam.startDate.day == exam.endDate.day) {
      return startFmt.format(exam.startDate);
    }
    return '${startFmt.format(exam.startDate)} to ${endFmt.format(exam.endDate)}';
  }

  @override
  Widget build(BuildContext context) {
    final exam = widget.exam;
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final status = exam.statusAt(_now);
    final isOngoing = status == ExamStatus.ongoing;
    final days = exam.remainingBeforeStart(_now).inDays;
    final bg = isDark ? semantic.card : semantic.tint;
    final rawTerm = widget.termLabel?.trim() ?? '';
    final termBadge = (rawTerm.isNotEmpty ? rawTerm : 'Academic calendar').toUpperCase();
    final titleText = widget.compact
        ? (exam.title.toLowerCase().contains('midterm')
            ? 'Midterm exams'
            : (exam.title.toLowerCase().contains('final')
                ? 'Semester finals'
                : exam.shortTitle))
        : exam.title;

    return AmraustCard(
      color: bg,
      radius: AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 12 : 20,
        widget.compact ? 10 : 18,
        widget.compact ? 12 : 20,
        widget.compact ? 11 : 18,
      ),
      onTap: widget.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.compact && widget.showTapHint) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? semantic.raisedTile : semantic.surface,
                borderRadius: BorderRadius.circular(AmraustRadii.pill),
              ),
              child: Text(
                isOngoing ? 'ONGOING · $termBadge' : termBadge,
                style: AmraustText.style(
                  size: 11.5,
                  weight: FontWeight.w700,
                  height: 1.15,
                  letterSpacing: 0.6,
                  color: semantic.action,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  titleText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: widget.compact ? 14 : 15.5,
                    weight: FontWeight.w600,
                    height: 1.25,
                    color: semantic.ink,
                  ),
                ),
              ),
              if (!widget.compact) ...[
                const SizedBox(width: 6),
                AmraustIcon('routine-calendar', size: 20, color: semantic.ink),
              ],
            ],
          ),
          SizedBox(height: widget.compact ? 4 : 8),
          if (isOngoing)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AmraustHighlighterLabel(
                  label: 'Day ${exam.currentOngoingDay(_now)} of ${exam.totalSpanDays}',
                ),
                const SizedBox(height: 6),
                Text(
                  '${exam.shortTitle} going on',
                  style: AmraustText.style(
                    size: 15.5,
                    weight: FontWeight.w700,
                    height: 1.25,
                    color: semantic.ink,
                  ),
                ),
              ],
            )
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$days',
                    style: AmraustText.style(
                      size: widget.compact ? 43 : 64,
                      weight: FontWeight.w800,
                      width: 86,
                      height: 0.95,
                      letterSpacing: -1,
                      color: semantic.ink,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    days == 1 ? 'day' : 'days',
                    style: AmraustText.style(
                      size: widget.compact ? 13 : 19,
                      weight: FontWeight.w700,
                      height: 1.0,
                      color: semantic.ink,
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(height: widget.compact ? 4 : 8),
          Text(
            _compactRangeLabel(exam),
            style: AmraustText.style(
              size: widget.compact ? 12 : 16,
              weight: widget.compact ? FontWeight.w500 : FontWeight.w700,
              height: 1.22,
              color: widget.compact ? semantic.inkMuted : semantic.ink,
            ),
          ),
          if (!widget.compact && widget.showTapHint) ...[
            const SizedBox(height: 8),
            Text(
              'View all exams & quiz timers',
              style: AmraustText.rowSubtitle(color: semantic.action),
            ),
          ],
        ],
      ),
    );
  }
}

/// Flat Amraust quiz countdown card matching `17-exams`.
///
/// The hero variant (`isHero: true`) uses the yellow highlighter block with
/// `#10201A` ink in both light and dark modes; secondary upcoming quizzes use
/// the quiet card surface so only the next quiz shouts.
class QuizCountdownCard extends StatefulWidget {
  const QuizCountdownCard({
    required this.quiz,
    super.key,
    this.isHero = true,
    this.onTap,
    this.onOptionsTap,
    this.onDelete,
    this.onTogglePin,
    this.onHide,
    this.onReport,
    this.onWithdraw,
  });

  final ScheduledQuiz quiz;
  final bool isHero;
  final VoidCallback? onTap;
  final VoidCallback? onOptionsTap;
  final VoidCallback? onDelete;
  final VoidCallback? onTogglePin;
  final VoidCallback? onHide;
  final VoidCallback? onReport;
  final VoidCallback? onWithdraw;

  @override
  State<QuizCountdownCard> createState() => _QuizCountdownCardState();
}

class _QuizCountdownCardState extends State<QuizCountdownCard> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _hasOptions =>
      widget.onOptionsTap != null ||
      widget.onTogglePin != null ||
      widget.onHide != null ||
      widget.onReport != null ||
      widget.onWithdraw != null ||
      widget.onDelete != null;

  void _openOptions() {
    if (widget.onOptionsTap != null) {
      widget.onOptionsTap!();
      return;
    }
    SharedQuizActions.showQuizOptionsDialog(
      context: context,
      quiz: widget.quiz,
      onTogglePin: widget.onTogglePin,
      onHide: widget.onHide,
      onReport: widget.onReport,
      onWithdraw: widget.onWithdraw,
      onDelete: widget.onDelete,
    );
  }

  @override
  Widget build(BuildContext context) {
    final quiz = widget.quiz;
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final (value, unit) = SharedQuizActions.countdownParts(quiz, _now);
    final remaining = quiz.remainingAt(_now);
    final hours = remaining.inHours.remainder(24);
    final days = remaining.inDays;
    final parts = remaining.inHours >= 1
        ? [('$days', days == 1 ? 'day' : 'days'), ('$hours', hours == 1 ? 'hr' : 'hrs')]
        : [(value, unit)];
    final dateFmt = DateFormat('EEE d MMM, h:mm a');
    final bg = widget.isHero
        ? semantic.highlight
        : (isDark ? semantic.card : semantic.tint);
    final fg = widget.isHero ? semantic.onHighlight : semantic.ink;
    final mutedFg = widget.isHero ? semantic.onHighlight : semantic.inkMuted;

    final metaParts = <String>[
      if (quiz.topic.trim().isNotEmpty) quiz.topic.trim(),
      if (quiz.isShared)
        SharedQuizActions.sourceSummary(quiz)
      else
        'Only you',
    ];

    return AmraustCard(
      color: bg,
      radius: widget.isHero ? AmraustRadii.hero : AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(12, 4, 8, 10),
      onTap: widget.onTap ?? (_hasOptions ? _openOptions : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.isHero ? 'Next quiz' : 'Upcoming quiz',
                  style: AmraustText.style(
                    size: 14,
                    weight: FontWeight.w600,
                    height: 1.3,
                    color: fg,
                  ),
                ),
              ),
              if (_hasOptions)
                Tooltip(
                  message: 'Quiz options',
                  child: Semantics(
                    button: true,
                    label: 'Quiz options',
                    child: InkWell(
                      onTap: _openOptions,
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: AmraustSizes.touchMin,
                        height: AmraustSizes.touchMin,
                        child: Center(
                          child: Text(
                            '⋮',
                            style: AmraustText.style(
                            size: 19,
                              weight: FontWeight.w800,
                              height: 1.0,
                              color: fg,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 5,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 132),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        for (final (index, (part, partUnit)) in parts.indexed) ...[
                        if (index > 0) const SizedBox(width: 5),
                        Text(
                          part,
                          style: AmraustText.style(
                            size: 42,
                            weight: FontWeight.w800,
                            width: 86,
                            height: 0.92,
                            color: fg,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          partUnit,
                          style: AmraustText.style(
                            size: 12,
                            weight: FontWeight.w700,
                            height: 1.0,
                            color: fg,
                          ),
                        ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                flex: 6,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        quiz.subjectName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AmraustText.style(
                          size: 15,
                          weight: FontWeight.w700,
                          height: 1.2,
                          color: fg,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dateFmt.format(quiz.dateTime),
                        style: AmraustText.style(
                          size: 12,
                          weight: FontWeight.w500,
                          height: 1.35,
                          color: mutedFg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              metaParts.join(' · '),
              style: AmraustText.style(
                size: 12,
                weight: FontWeight.w500,
                height: 1.38,
                color: mutedFg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
