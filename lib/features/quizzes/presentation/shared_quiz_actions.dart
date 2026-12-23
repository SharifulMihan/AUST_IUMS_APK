import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../exams/domain/exam_models.dart';
import '../domain/shared_quiz.dart';

/// Shared UI actions for pinning, hiding (with Undo), reporting, and
/// withdrawing shared section quizzes from Home or Exams screens.
abstract final class SharedQuizActions {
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

  static Future<void> reportQuiz(
    BuildContext context,
    WidgetRef ref,
    ScheduledQuiz quiz,
  ) async {
    final remoteId = quiz.remoteId ?? '';
    final sectionKey = quiz.sectionKey ?? ref.read(sectionKeyProvider) ?? '';
    if (remoteId.isEmpty || sectionKey.isEmpty) return;

    var selected = QuizReportReason.wrongDate;
    final confirmed = await showDialog<QuizReportReason>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Report Shared Quiz'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Why are you reporting "${quiz.subjectName}"? '
                'Quizzes reported by 3 classmates are automatically hidden.',
                style: ctx.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              for (final reason in QuizReportReason.values)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    selected == reason
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: selected == reason ? ctx.colors.primary : null,
                  ),
                  title: Text(reason.label),
                  onTap: () => setState(() => selected = reason),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(selected),
              child: const Text('Submit Report'),
            ),
          ],
        ),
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
            content: Text('Report submitted. Thank you for helping keep your section accurate.'),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not submit report (you may have already reported this quiz).'),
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

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove for Everyone?'),
        content: Text(
          'This will remove "${quiz.subjectName}" from your section\'s shared quiz list.\n\n'
          'Classmates who pinned this quiz will keep their saved local copy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    final repo = ref.read(sharedQuizRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    if (repo == null) return;

    try {
      await repo.withdrawQuiz(sectionKey: sectionKey, quizId: remoteId);
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Removed "${quiz.subjectName}" for everyone.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not remove quiz. Please try again.')),
        );
      }
    }
  }
}
