import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_theme.dart';
import '../../../design/tokens/app_tokens.dart';
import '../domain/exam_models.dart';

/// Animated, live-ticking hero countdown card for an upcoming or ongoing major
/// AUST exam (Midterm / Semester Final).
class MajorExamCountdownCard extends StatefulWidget {
  const MajorExamCountdownCard({
    required this.exam,
    super.key,
    this.onTap,
    this.showTapHint = true,
    this.compact = false,
  });

  final AcademicExamEvent exam;
  final VoidCallback? onTap;
  final bool showTapHint;
  final bool compact;

  @override
  State<MajorExamCountdownCard> createState() => _MajorExamCountdownCardState();
}

class _MajorExamCountdownCardState extends State<MajorExamCountdownCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late DateTime _now;
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _tickTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exam = widget.exam;
    final status = exam.statusAt(_now);
    final isOngoing = status == ExamStatus.ongoing;
    final remaining = exam.remainingBeforeStart(_now);
    final days = remaining.inDays;
    final hours = remaining.inHours % 24;
    final minutes = remaining.inMinutes % 60;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isOngoing
              ? const <Color>[
                  Color(0xFF065F46),
                  Color(0xFF059669),
                  Color(0xFF10B981),
                ]
              : const <Color>[
                  Color(0xFF05382B),
                  Color(0xFF065F46),
                  Color(0xFF047857),
                ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF064E3B).withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          splashColor: Colors.white.withValues(alpha: 0.12),
          child: Stack(
            children: [
              // Subtle animated decorative glow orb in top-right
              Positioned(
                top: -28,
                right: -28,
                child: AnimatedBuilder(
                  animation: _pulseController,
                  builder: (_, _) {
                    final scale = 0.92 + (_pulseController.value * 0.16);
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(
                            alpha: 0.06 + (_pulseController.value * 0.05),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              Padding(
                padding: EdgeInsets.all(
                  widget.compact ? AppSpacing.md : AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Semester pill + official exam date range
                    Row(
                      children: [
                        Flexible(
                          child: _LivePulseBadge(
                            controller: _pulseController,
                            label: isOngoing
                                ? 'ONGOING · SPRING 2026'
                                : 'SPRING 2026',
                            isLive: isOngoing,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            exam.dateRangeLabel,
                            textAlign: TextAlign.end,
                            style: context.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFD1FAE5),
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    // Clean Exam Title
                    Text(
                      exam.title,
                      style: context.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Countdown clock or Ongoing state banner
                    if (isOngoing)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.md,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              color: Color(0xFFA7F3D0),
                              size: 24,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${exam.shortTitle} is going on!',
                                    style:
                                        context.textTheme.titleSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Day ${exam.currentOngoingDay(_now)} of ${exam.totalSpanDays} · Best of luck!',
                                    style:
                                        context.textTheme.bodySmall?.copyWith(
                                      color: const Color(0xFFD1FAE5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: _ClockDigitTile(
                              value: days.toString().padLeft(2, '0'),
                              label: days == 1 ? 'DAY' : 'DAYS',
                            ),
                          ),
                          _AnimatedColon(controller: _pulseController),
                          Expanded(
                            child: _ClockDigitTile(
                              value: hours.toString().padLeft(2, '0'),
                              label: hours == 1 ? 'HOUR' : 'HOURS',
                            ),
                          ),
                          if (!widget.compact) ...[
                            _AnimatedColon(controller: _pulseController),
                            Expanded(
                              child: _ClockDigitTile(
                                value: minutes.toString().padLeft(2, '0'),
                                label: 'MINS',
                                subtle: true,
                              ),
                            ),
                          ],
                        ],
                      ),

                    if (widget.showTapHint) ...[
                      const SizedBox(height: AppSpacing.sm + 2),
                      Row(
                        children: [
                          Icon(
                            Icons.event_available_rounded,
                            size: 15,
                            color: Colors.white.withValues(alpha: 0.80),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'View all exams & quiz timers',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.86),
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                            color: Colors.white.withValues(alpha: 0.90),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LivePulseBadge extends StatelessWidget {
  const _LivePulseBadge({
    required this.controller,
    required this.label,
    required this.isLive,
  });

  final AnimationController controller;
  final String label;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: isLive ? 0.24 : 0.16),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: controller,
            builder: (_, _) => Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isLive
                    ? const Color(0xFF6EE7B7)
                    : const Color(0xFFA7F3D0),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6EE7B7)
                        .withValues(alpha: 0.4 + controller.value * 0.5),
                    blurRadius: 6 + controller.value * 4,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.labelSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClockDigitTile extends StatelessWidget {
  const _ClockDigitTile({
    required this.value,
    required this.label,
    this.subtle = false,
  });

  final String value;
  final String label;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: subtle ? 0.11 : 0.17),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: Colors.white.withValues(alpha: subtle ? 0.12 : 0.22),
        ),
      ),
      child: Column(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, anim) =>
                FadeTransition(opacity: anim, child: child),
            child: Text(
              value,
              key: ValueKey<String>(value),
              style: AppTheme.tabularNumbersStyle(
                context.textTheme.headlineMedium!.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 28,
                  height: 1.05,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: const Color(0xFFD1FAE5),
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedColon extends StatelessWidget {
  const _AnimatedColon({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Opacity(
          opacity: 0.35 + controller.value * 0.65,
          child: Text(
            ':',
            style: context.textTheme.headlineSmall?.copyWith(
              color: const Color(0xFFA7F3D0),
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

enum _SharedQuizMenuAction { pin, hide, report, withdraw }

/// Highlighted sapphire-blue quiz countdown banner so manually scheduled
/// and section-shared quizzes stand out distinctly on Home & Exams screens.
class QuizCountdownCard extends StatefulWidget {
  const QuizCountdownCard({
    required this.quiz,
    super.key,
    this.onTap,
    this.onDelete,
    this.onTogglePin,
    this.onHide,
    this.onReport,
    this.onWithdraw,
  });

  final ScheduledQuiz quiz;
  final VoidCallback? onTap;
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

  @override
  Widget build(BuildContext context) {
    final quiz = widget.quiz;
    final rem = quiz.remainingAt(_now);
    final isUrgent = rem.inHours < 24;
    final days = rem.inDays;
    final hours = rem.inHours % 24;
    final mins = rem.inMinutes % 60;
    final dateFmt = DateFormat('EEE, d MMM · h:mm a');

    final primaryVal = days > 0 ? '${days}d ${hours}h' : '${hours}h ${mins}m';
    final subCaption = isUrgent ? 'Soon' : 'Remaining';

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF172554),
            Color(0xFF1E3A8A),
            Color(0xFF2563EB),
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: const Color(0xFF60A5FA).withValues(alpha: 0.32),
          width: 1.1,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.26),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          splashColor: Colors.white.withValues(alpha: 0.14),
          child: Stack(
            children: [
              // Luminous royal-blue corner glow
              Positioned(
                right: -24,
                top: -24,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF93C5FD).withValues(alpha: 0.14),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    // Frosted alarm badge
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.24),
                        ),
                      ),
                      child: const Icon(
                        Icons.alarm_rounded,
                        color: Color(0xFFBAE6FD),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm + 2),

                    // Center subject & schedule details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
                                ),
                                child: Text(
                                  'QUIZ',
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFFBAE6FD),
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  dateFmt.format(quiz.dateTime),
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFFDBEAFE),
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            quiz.subjectName,
                            style: context.textTheme.titleSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (quiz.topic.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              quiz.topic.trim(),
                              style: context.textTheme.bodySmall?.copyWith(
                                color: const Color(0xFFBFDBFE),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          if (quiz.isShared) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                _SharedQuizHintChip(
                                  icon: quiz.wasRemovedByPoster
                                      ? Icons.push_pin_rounded
                                      : quiz.isMine
                                          ? Icons.person_outline_rounded
                                          : Icons.groups_rounded,
                                  label: quiz.wasRemovedByPoster
                                      ? 'Removed by the original poster · kept because you pinned it'
                                      : quiz.isMine
                                          ? 'Added by you'
                                          : 'Added by a classmate from your section',
                                ),
                                if (quiz.isPinned && !quiz.wasRemovedByPoster)
                                  const _SharedQuizHintChip(
                                    icon: Icons.push_pin_rounded,
                                    label: 'Pinned',
                                  ),
                                if (quiz.isPendingUpload)
                                  const _SharedQuizHintChip(
                                    icon: Icons.cloud_upload_outlined,
                                    label: 'Pending upload',
                                  ),
                                if (quiz.isMine && quiz.reportCount >= 3)
                                  const _SharedQuizHintChip(
                                    icon: Icons.flag_outlined,
                                    label: 'Reported by classmates, please verify',
                                    warning: true,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),

                    // Sculpted high-contrast countdown tile
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isUrgent
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: isUrgent
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            primaryVal,
                            style: AppTheme.tabularNumbersStyle(
                              context.textTheme.labelLarge!.copyWith(
                                color: isUrgent
                                    ? const Color(0xFF1E3A8A)
                                    : Colors.white,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subCaption,
                            style: context.textTheme.labelSmall?.copyWith(
                              fontSize: 9.5,
                              color: isUrgent
                                  ? const Color(0xFF2563EB)
                                  : const Color(0xFFBAE6FD),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (quiz.isShared &&
                        (widget.onTogglePin != null ||
                            widget.onHide != null ||
                            widget.onReport != null ||
                            widget.onWithdraw != null))
                      PopupMenuButton<_SharedQuizMenuAction>(
                        tooltip: 'Quiz options',
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          size: 20,
                          color: Color(0xFFDBEAFE),
                        ),
                        onSelected: (action) {
                          switch (action) {
                            case _SharedQuizMenuAction.pin:
                              widget.onTogglePin?.call();
                            case _SharedQuizMenuAction.hide:
                              widget.onHide?.call();
                            case _SharedQuizMenuAction.report:
                              widget.onReport?.call();
                            case _SharedQuizMenuAction.withdraw:
                              widget.onWithdraw?.call();
                          }
                        },
                        itemBuilder: (ctx) => <PopupMenuEntry<_SharedQuizMenuAction>>[
                          if (widget.onTogglePin != null)
                            PopupMenuItem<_SharedQuizMenuAction>(
                              value: _SharedQuizMenuAction.pin,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    quiz.isPinned
                                        ? Icons.push_pin_outlined
                                        : Icons.push_pin_rounded,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      quiz.isPinned ? 'Unpin' : 'Pin',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (widget.onHide != null)
                            const PopupMenuItem<_SharedQuizMenuAction>(
                              value: _SharedQuizMenuAction.hide,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.visibility_off_outlined, size: 18),
                                  SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      'Hide from my home',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (widget.onReport != null &&
                              !quiz.isMine &&
                              !quiz.wasRemovedByPoster)
                            const PopupMenuItem<_SharedQuizMenuAction>(
                              value: _SharedQuizMenuAction.report,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.flag_outlined, size: 18),
                                  SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      'Report…',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (widget.onWithdraw != null &&
                              quiz.isMine &&
                              !quiz.wasRemovedByPoster)
                            const PopupMenuItem<_SharedQuizMenuAction>(
                              value: _SharedQuizMenuAction.withdraw,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.delete_forever_outlined,
                                    size: 18,
                                    color: Color(0xFFDC2626),
                                  ),
                                  SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      'Remove for everyone',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: Color(0xFFDC2626)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      )
                    else if (!quiz.isShared && widget.onDelete != null) ...[
                      const SizedBox(width: 2),
                      IconButton(
                        tooltip: 'Remove quiz',
                        onPressed: widget.onDelete,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: Color(0xFFFCA5A5),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedQuizHintChip extends StatelessWidget {
  const _SharedQuizHintChip({
    required this.icon,
    required this.label,
    this.warning = false,
  });

  final IconData icon;
  final String label;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: warning
            ? const Color(0xFFF59E0B).withValues(alpha: 0.28)
            : Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: warning
              ? const Color(0xFFFCD34D).withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.20),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12,
            color: warning ? const Color(0xFFFEF08A) : const Color(0xFFBAE6FD),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                color: warning
                    ? const Color(0xFFFEF08A)
                    : const Color(0xFFE0F2FE),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
