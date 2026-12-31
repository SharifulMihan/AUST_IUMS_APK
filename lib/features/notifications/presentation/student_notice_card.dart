import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../domain/student_messages.dart';

const Set<String> kShellTabRoutes = <String>{
  '/home',
  '/routine',
  '/quizzes',
  '/more',
};

/// Navigates cleanly to either a bottom-bar shell tab (`go`) or a stack route (`push`).
void openStudentMessageRoute(BuildContext context, String route) {
  final path = Uri.tryParse(route)?.path ?? route;
  if (kShellTabRoutes.contains(path)) {
    context.go(route);
  } else {
    context.push(route);
  }
}

/// Human-friendly label for an allowlisted scheduled message action route.
String studentMessageActionLabel(String route) {
  return switch (Uri.tryParse(route)?.path ?? route) {
    '/home' => 'Open Home',
    '/routine' => 'Open Routine',
    '/all-routines' => 'Open All routines',
    '/exams' => 'Open Exams',
    '/quizzes' => 'Open Quizzes',
    '/results' => 'Open Results',
    '/payments' => 'Open Payments',
    '/notices' => 'Open Notices',
    '/clubs' => 'Open Clubs',
    '/bus' => 'Open Bus schedule',
    '/holidays' => 'Open Holidays',
    '/notifications' => 'Open Notifications',
    '/settings' => 'Open Settings',
    '/more' => 'Open More',
    _ => 'Open',
  };
}

/// Shows the full text of a scheduled announcement inside an Amraust sheet/dialog.
Future<void> showScheduledMessageSheet(
  BuildContext context,
  ResolvedScheduledMessage message, {
  VoidCallback? onAction,
}) {
  final badge = switch (message.style) {
    StudentMessageStyle.important => 'Update',
    StudentMessageStyle.celebration => 'Special',
    StudentMessageStyle.normal => null,
  };
  return showAmraustSheetOrDialog<void>(
    context: context,
    builder: (ctx) {
      final semantic = ctx.semantic;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (badge != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: AmraustHighlighterLabel(label: badge),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            message.title,
            style: AmraustText.sheetTitle(color: semantic.ink),
          ),
          const SizedBox(height: 8),
          Text(
            message.body,
            style: AmraustText.style(
              size: 16,
              height: 1.4,
              color: semantic.inkMuted,
            ),
          ),
          const SizedBox(height: 20),
          if (message.action != null)
            AmraustButton(
              label: studentMessageActionLabel(message.action!),
              onPressed: () {
                Navigator.of(ctx).pop();
                if (onAction != null) {
                  onAction();
                } else {
                  openStudentMessageRoute(context, message.action!);
                }
              },
            )
          else
            AmraustButton(
              label: 'Done',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
        ],
      );
    },
  );
}

/// A quiet note for today, without an unread badge or a history to clear.
class StudentNoticeCard extends StatelessWidget {
  const StudentNoticeCard(this.notice, {super.key});

  final StudentNotice notice;

  @override
  Widget build(BuildContext context) {
    final icon = switch (notice.occasion) {
      StudentOccasion.thursday => 'moon',
      StudentOccasion.friday => 'edit',
      StudentOccasion.saturday => 'sun',
      StudentOccasion.holiday => 'routine-calendar',
    };
    return AmraustCard(
      margin: EdgeInsets.zero,
      child: AmraustRow(
        padding: EdgeInsets.zero,
        crossAxisAlignment: CrossAxisAlignment.start,
        leading: AmraustIcon(icon, color: context.semantic.action, size: 22),
        title: notice.message.title,
        subtitle: notice.message.body,
      ),
    );
  }
}

/// Scheduled campus announcement card for Notifications Hub & Exam Week slot.
class ScheduledAnnouncementCard extends StatelessWidget {
  const ScheduledAnnouncementCard(
    this.message, {
    super.key,
    this.isUnread = false,
    this.onTap,
  });

  final ResolvedScheduledMessage message;
  final bool isUnread;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final (icon, badge, cardColor) = switch (message.style) {
      StudentMessageStyle.important => ('announcement', 'Update', semantic.tint),
      StudentMessageStyle.celebration => ('sun', 'Special', semantic.card),
      StudentMessageStyle.normal => ('routine-calendar', null, semantic.card),
    };

    return AmraustCard(
      key: Key('scheduled_announcement_${message.id}'),
      color: cardColor,
      radius: AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null || isUnread) ...[
            Row(
              children: [
                if (badge != null) AmraustHighlighterLabel(label: badge),
                const Spacer(),
                if (isUnread)
                  Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: semantic.highlight,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: semantic.onHighlight.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          AmraustRow(
            padding: EdgeInsets.zero,
            crossAxisAlignment: CrossAxisAlignment.start,
            leading: AmraustIcon(icon, color: semantic.action, size: 22),
            title: message.title,
            subtitle: message.body,
          ),
          if (message.action != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Flexible(
                  child: Text(
                    studentMessageActionLabel(message.action!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AmraustText.style(
                      size: 14,
                      weight: FontWeight.w600,
                      height: 1.25,
                      color: semantic.action,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                AmraustIcon('chevron-right', size: 16, color: semantic.action),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
