import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../exams/domain/exam_models.dart';
import '../domain/shared_quiz.dart';

/// Shared UI actions and Amraust sheets/dialogs for managing private and
/// section-shared quizzes from Home or Exams screens.
abstract final class SharedQuizActions {
  /// Formats the headline countdown number + unit for a quiz preview card.
  static (String value, String unit) countdownParts(
    ScheduledQuiz quiz,
    DateTime now,
  ) {
    final rem = quiz.remainingAt(now);
    if (rem.inDays >= 1) {
      final d = rem.inDays;
      return ('$d', d == 1 ? 'day' : 'days');
    }
    if (rem.inHours >= 1) {
      final h = rem.inHours;
      return ('$h', h == 1 ? 'hr' : 'hrs');
    }
    final m = rem.inMinutes.clamp(0, 59);
    return ('$m', 'min');
  }

  /// Concise source metadata string for cards and the options sheet.
  static String sourceSummary(ScheduledQuiz quiz) {
    if (!quiz.isShared) {
      return 'Private quiz · Only you see this';
    }
    final parts = <String>[
      if (quiz.wasRemovedByPoster)
        'Removed by the original poster · kept because you pinned it'
      else if (quiz.isMine)
        'Added by you'
      else
        'Added by a classmate',
      if (quiz.isPinned && !quiz.wasRemovedByPoster) 'Pinned',
      if (quiz.isPendingUpload) 'Pending upload',
      if (quiz.isMine && quiz.reportCount >= QuizListMerger.reportAutoHideThreshold)
        'Reported by classmates, please verify',
    ];
    return parts.join(' · ');
  }

  /// Opens the Amraust Quiz Options bottom sheet (phone) or centered dialog
  /// (tablet) using direct callbacks. Reusable by standalone `QuizCountdownCard`.
  static Future<void> showQuizOptionsDialog({
    required BuildContext context,
    required ScheduledQuiz quiz,
    VoidCallback? onTogglePin,
    VoidCallback? onHide,
    VoidCallback? onReport,
    VoidCallback? onWithdraw,
    VoidCallback? onDelete,
    VoidCallback? onEdit,
  }) {
    final now = DateTime.now();
    final (value, unit) = countdownParts(quiz, now);
    final dateFmt = DateFormat('EEE d MMMM, h:mm a');

    return showAmraustSheetOrDialog<void>(
      context: context,
      builder: (ctx) {
        final semantic = ctx.semantic;
        final isDark = ctx.isDarkMode;
        final showPin = quiz.isShared && onTogglePin != null;
        final showHide = quiz.isShared && onHide != null;
        final showReport = quiz.isShared &&
            !quiz.isMine &&
            !quiz.wasRemovedByPoster &&
            onReport != null;
        final showWithdraw = quiz.isShared &&
            quiz.isMine &&
            !quiz.wasRemovedByPoster &&
            onWithdraw != null;
        final showDelete = !quiz.isShared && onDelete != null;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Yellow countdown preview card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: semantic.highlight,
                borderRadius: BorderRadius.circular(AmraustRadii.hero),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 68,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            value,
                            style: AmraustText.style(
                              size: 52,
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
                            size: 15.5,
                            weight: FontWeight.w700,
                            height: 1.15,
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
                          quiz.subjectName,
                          style: AmraustText.style(
                            size: 22,
                            weight: FontWeight.w700,
                            height: 1.12,
                            color: semantic.onHighlight,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          dateFmt.format(quiz.dateTime),
                          style: AmraustText.style(
                            size: 15,
                            weight: FontWeight.w500,
                            height: 1.35,
                            color: semantic.onHighlight,
                          ),
                        ),
                        if (quiz.room.isNotEmpty) Text('Room ${quiz.room}'),
                        if (quiz.topic.trim().isNotEmpty)
                          Text(
                            quiz.topic.trim(),
                            style: AmraustText.style(
                              size: 14.5,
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
            const SizedBox(height: 14),
            Text(
              sourceSummary(quiz),
              style: AmraustText.style(
                size: 14.5,
                weight: FontWeight.w400,
                height: 1.35,
                color: semantic.inkMuted,
              ),
            ),
            const SizedBox(height: 10),
            if (onEdit != null &&
                !quiz.wasRemovedByPoster &&
                !quiz.isPendingUpload &&
                quiz.isUpcomingAt(now))
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  onEdit();
                },
                child: const Text('Edit quiz'),
              ),
            if (showPin)
              AmraustRow(
                padding: const EdgeInsets.symmetric(vertical: 7),
                borderRadius: BorderRadius.circular(AmraustRadii.tile),
                leading: AmraustIconTile(
                  iconName: 'pin',
                  onDarkCard: isDark,
                ),
                title: quiz.isPinned ? 'Unpin' : 'Pin',
                subtitle: quiz.isPinned
                    ? 'Remove pinned copy from your phone'
                    : 'Keep it on your phone even if the poster removes it',
                onTap: () {
                  Navigator.of(ctx).pop();
                  onTogglePin();
                },
              ),
            if (showHide)
              AmraustRow(
                padding: const EdgeInsets.symmetric(vertical: 7),
                borderRadius: BorderRadius.circular(AmraustRadii.tile),
                leading: AmraustIconTile(
                  iconName: 'eye-off',
                  onDarkCard: isDark,
                ),
                title: 'Hide from my Home',
                subtitle: 'Only you stop seeing it',
                onTap: () {
                  Navigator.of(ctx).pop();
                  onHide();
                },
              ),
            if (showReport)
              AmraustRow(
                padding: const EdgeInsets.symmetric(vertical: 7),
                borderRadius: BorderRadius.circular(AmraustRadii.tile),
                leading: AmraustIconTile(
                  iconName: 'flag',
                  onDarkCard: isDark,
                ),
                title: 'Report as wrong',
                subtitle: 'Three reports hide it for the whole section',
                onTap: () {
                  Navigator.of(ctx).pop();
                  onReport();
                },
              ),
            if (showWithdraw)
              AmraustRow(
                padding: const EdgeInsets.symmetric(vertical: 7),
                borderRadius: BorderRadius.circular(AmraustRadii.tile),
                leading: const AmraustIconTile(
                  iconName: 'trash',
                  danger: true,
                ),
                title: 'Remove for everyone',
                titleColor: semantic.danger,
                subtitle: 'Classmates who pinned it keep their copy',
                onTap: () {
                  Navigator.of(ctx).pop();
                  onWithdraw();
                },
              ),
            if (showDelete)
              AmraustRow(
                padding: const EdgeInsets.symmetric(vertical: 7),
                borderRadius: BorderRadius.circular(AmraustRadii.tile),
                leading: const AmraustIconTile(
                  iconName: 'trash',
                  danger: true,
                ),
                title: 'Remove quiz',
                titleColor: semantic.danger,
                subtitle: 'Delete this private countdown from your phone',
                onTap: () {
                  Navigator.of(ctx).pop();
                  onDelete();
                },
              ),
          ],
        );
      },
    );
  }

  static Future<void> editQuiz(
    BuildContext context,
    WidgetRef ref,
    ScheduledQuiz quiz,
  ) async {
    var time = quiz.dateTime;
    var topic = quiz.topic;
    var room = quiz.room;
    var saving = false;
    String? error;
    final revision = ref.read(appSessionProvider).sessionRevision;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (ctx, rebuild) => AlertDialog(
          title: Text('Edit ${quiz.subjectName}'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: saving
                    ? null
                    : () async {
                        final today = DateTime.now();
                        final last = today.add(const Duration(days: 120));
                        final date = await showDatePicker(
                          context: ctx,
                          initialDate: time.isAfter(last) ? last : time,
                          firstDate: today,
                          lastDate: last,
                        );
                        if (date == null || !ctx.mounted) return;
                        final clock = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay.fromDateTime(time),
                        );
                        if (clock != null && ctx.mounted) {
                          rebuild(
                            () => time = DateTime(
                              date.year,
                              date.month,
                              date.day,
                              clock.hour,
                              clock.minute,
                            ),
                          );
                        }
                      },
                child: Text(DateFormat('EEE d MMM, h:mm a').format(time)),
              ),
              TextFormField(
                initialValue: topic,
                enabled: !saving,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Topic'),
                onChanged: (v) => topic = v,
              ),
              TextFormField(
                initialValue: room,
                enabled: !saving,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Room'),
                onChanged: (v) => room = v,
              ),
              if (error != null) Text(error!),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: saving
                  ? null
                  : () async {
                      final now = DateTime.now();
                      if (!time.isAfter(now) ||
                          !time.isBefore(now.add(const Duration(days: 120)))) {
                        rebuild(
                          () => error = 'Choose a future time within 120 days.',
                        );
                        return;
                      }
                      if (!context.mounted ||
                          ref.read(appSessionProvider).sessionRevision !=
                              revision) {
                        Navigator.pop(dialog);
                        return;
                      }
                      rebuild(() => saving = true);
                      try {
                        if (quiz.isShared) {
                          final repo = ref.read(sharedQuizRepositoryProvider);
                          if (repo == null ||
                              quiz.sectionKey != ref.read(sectionKeyProvider)) {
                            throw const ServerFailure(
                              'Reconnect to your section to edit this quiz.',
                            );
                          }
                          await repo.editSharedQuiz(
                            quiz,
                            dateTime: time,
                            room: room,
                            topic: topic,
                          );
                        } else {
                          await ref
                              .read(scheduledQuizzesProvider.notifier)
                              .editPrivateQuiz(
                                quiz,
                                quiz.copyWith(
                                  dateTime: time,
                                  room: room.trim(),
                                  topic: topic.trim(),
                                ),
                              );
                        }
                        if (dialog.mounted) Navigator.pop(dialog);
                      } catch (e) {
                        if (ctx.mounted) {
                          rebuild(() {
                            saving = false;
                            error = e is ServerFailure ? e.message : 'Could not save. Check your connection and editing permission.';
                          });
                        }
                      }
                    },
              child: Text(saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> togglePin(
    BuildContext context,
    WidgetRef ref,
    ScheduledQuiz quiz,
  ) async {
    final remoteId = quiz.remoteId ?? '';
    if (remoteId.isEmpty) return;

    final notifier = ref.read(localQuizPersonalProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    if (quiz.isPinned) {
      await notifier.unpinQuiz(remoteId);
      messenger.showSnackBar(
        SnackBar(content: Text('Unpinned "${quiz.subjectName}".')),
      );
    } else {
      await notifier.pinQuiz(quiz);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Pinned "${quiz.subjectName}" — it stays on your phone even if removed by the poster.',
          ),
        ),
      );
    }
  }

  static Future<void> hideWithUndo(
    BuildContext context,
    WidgetRef ref,
    ScheduledQuiz quiz,
  ) async {
    final remoteId = quiz.remoteId ?? '';
    if (remoteId.isEmpty) return;

    final notifier = ref.read(localQuizPersonalProvider.notifier);
    await notifier.hideQuiz(remoteId);
    if (!context.mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Hidden "${quiz.subjectName}" from your Home.'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => notifier.unhideQuiz(remoteId),
          ),
        ),
      );
  }

  static String _reportReasonDisplay(QuizReportReason reason) => switch (reason) {
        QuizReportReason.other => 'Something else',
        _ => reason.label,
      };

  static Future<void> reportQuiz(
    BuildContext context,
    WidgetRef ref,
    ScheduledQuiz quiz,
  ) async {
    final remoteId = quiz.remoteId ?? '';
    final sectionKey = quiz.sectionKey ?? ref.read(sectionKeyProvider) ?? '';
    if (remoteId.isEmpty || sectionKey.isEmpty) return;

    var selected = QuizReportReason.wrongDate;
    final dateLabel = DateFormat('EEE d MMMM').format(quiz.dateTime);
    final confirmed = await showAmraustSheetOrDialog<QuizReportReason>(
      context: context,
      title: 'What is wrong with this quiz?',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final semantic = ctx.semantic;
          final isDark = ctx.isDarkMode;
          final rowBg = isDark ? semantic.raisedTile : semantic.tint;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${quiz.subjectName}, $dateLabel',
                style: AmraustText.style(
                  size: 16,
                  weight: FontWeight.w400,
                  height: 1.4,
                  color: semantic.inkMuted,
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < QuizReportReason.values.length; i++) ...[
                _ReportRadioRow(
                  label: _reportReasonDisplay(QuizReportReason.values[i]),
                  selected: selected == QuizReportReason.values[i],
                  backgroundColor: rowBg,
                  onTap: () =>
                      setState(() => selected = QuizReportReason.values[i]),
                ),
                if (i < QuizReportReason.values.length - 1)
                  const SizedBox(height: 8),
              ],
              const SizedBox(height: 14),
              Text(
                'After three reports it is hidden for the whole section.',
                style: AmraustText.style(
                  size: 15,
                  weight: FontWeight.w400,
                  height: 1.4,
                  color: semantic.inkMuted,
                ),
              ),
              const SizedBox(height: 18),
              AmraustButton(
                label: 'Send report',
                onPressed: () => Navigator.of(ctx).pop(selected),
              ),
              const SizedBox(height: 6),
              AmraustButton(
                label: 'Cancel',
                variant: AmraustButtonVariant.text,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == null || !context.mounted) return;
    final repo = ref.read(sharedQuizRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    if (repo == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Reporting is available in live mode.')),
      );
      return;
    }

    try {
      await repo.reportQuiz(
        sectionKey: sectionKey,
        quizId: remoteId,
        reason: confirmed,
      );
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Report submitted. Thank you for helping keep your section accurate.',
            ),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Could not submit report (you may have already reported this quiz).',
            ),
          ),
        );
      }
    }
  }

  static Future<void> withdrawForEveryone(
    BuildContext context,
    WidgetRef ref,
    ScheduledQuiz quiz,
  ) async {
    final remoteId = quiz.remoteId ?? '';
    final sectionKey = quiz.sectionKey ?? ref.read(sectionKeyProvider) ?? '';
    if (remoteId.isEmpty || sectionKey.isEmpty) return;

    final confirmed = await showAmraustSheetOrDialog<bool>(
      context: context,
      title: 'Remove for everyone?',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'This removes "${quiz.subjectName}" from your section\'s shared quiz list.\n\n'
            'Classmates who pinned this quiz will keep their saved local copy.',
            style: AmraustText.body(color: ctx.semantic.inkMuted),
          ),
          const SizedBox(height: 22),
          AmraustButton(
            label: 'Remove for everyone',
            variant: AmraustButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
          const SizedBox(height: 6),
          AmraustButton(
            label: 'Cancel',
            variant: AmraustButtonVariant.text,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    final repo = ref.read(sharedQuizRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    if (repo == null) return;

    try {
      final studentId = ref.read(appIdentityProvider)?.studentId ??
          ref.read(appSessionProvider).studentId ??
          ref.read(appPreferencesProvider)?.lastStudentId;
      await repo.withdrawQuiz(
        sectionKey: sectionKey,
        quizId: remoteId,
        studentId: studentId,
      );
      await ref
          .read(appPreferencesProvider)
          ?.removeCachedSharedQuiz(sectionKey, remoteId);
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Removed "${quiz.subjectName}" for everyone.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not remove quiz. Please try again.'),
          ),
        );
      }
    }
  }
}

class _ReportRadioRow extends StatelessWidget {
  const _ReportRadioRow({
    required this.label,
    required this.selected,
    required this.backgroundColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color backgroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(18);

    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      child: Material(
        color: backgroundColor,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? semantic.surface : Colors.transparent,
                      border: Border.all(
                        color: selected ? semantic.action : semantic.inkMuted,
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: selected
                        ? Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: semantic.action,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      style: AmraustText.style(
                        size: 17,
                        weight: FontWeight.w600,
                        height: 1.3,
                        color: semantic.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
