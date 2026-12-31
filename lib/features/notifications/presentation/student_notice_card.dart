import 'package:flutter_svg/flutter_svg.dart';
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

class StudentCardStyle {
  const StudentCardStyle(this.illustration, this.light, this.dark);

  final String illustration;
  final Color light;
  final Color dark;

  Color background(BuildContext context) => context.isDarkMode ? dark : light;

  Widget illustrationWidget() => SvgPicture.asset(
    'assets/icons/$illustration.svg',
    width: 70,
    height: 64,
    excludeFromSemantics: true,
  );
}

/// Match calendar names independently of the rotating greeting text.
StudentCardStyle holidayCardStyle(String? name) {
  final key = name
      ?.toLowerCase()
      .replaceAll(RegExp(r"[-’']"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return switch (key) {
    'shab e meraj' => const StudentCardStyle(
      'holiday-meraj',
      Color(0xFFE4EBFF),
      Color(0xFF1D2644),
    ),
    'shab e barat' => const StudentCardStyle(
      'holiday-barat',
      Color(0xFFF1E7FF),
      Color(0xFF322443),
    ),
    'sharaswati puja' || 'saraswati puja' => const StudentCardStyle(
      'holiday-saraswati',
      Color(0xFFFFF4BE),
      Color(0xFF382E12),
    ),
    'martyr day & international mother language day' ||
    'international mother language day' => const StudentCardStyle(
      'holiday-ekushey',
      Color(0xFFF2EEE9),
      Color(0xFF292727),
    ),
    'jumatul bidah' => const StudentCardStyle(
      'holiday-jummah',
      Color(0xFFEAF4D8),
      Color(0xFF26321D),
    ),
    'shab e quadar' || 'shab e qadr' => const StudentCardStyle(
      'holiday-qadr',
      Color(0xFFE1F3FA),
      Color(0xFF152D40),
    ),
    'eid ul fitr' || 'eid al fitr' => const StudentCardStyle(
      'holiday-fitr',
      Color(0xFFD4F6E9),
      Color(0xFF10372E),
    ),
    'independence and national day' ||
    'independence day' => const StudentCardStyle(
      'holiday-independence',
      Color(0xFFDDF1DA),
      Color(0xFF19371F),
    ),
    'bengali new year s day' ||
    'pohela boishakh' ||
    'pahela baishakh' ||
    'bengali new year' => const StudentCardStyle(
      'holiday-boishakh',
      Color(0xFFFFE1D6),
      Color(0xFF46211D),
    ),
    'may day' => const StudentCardStyle(
      'holiday-may-day',
      Color(0xFFFCE3E7),
      Color(0xFF3A2029),
    ),
    'eid ul azha & bouddha purnima' ||
    'eid ul adha & buddha purnima' => const StudentCardStyle(
      'holiday-azha-purnima',
      Color(0xFFFFF1D3),
      Color(0xFF382D1D),
    ),
    'eid ul azha' || 'eid ul adha' || 'eid al adha' => const StudentCardStyle(
      'holiday-azha',
      Color(0xFFDAF2DF),
      Color(0xFF1F3628),
    ),
    'buddha purnima' || 'bouddha purnima' => const StudentCardStyle(
      'holiday-purnima',
      Color(0xFFF8E4F4),
      Color(0xFF39253A),
    ),
    'ashura' => const StudentCardStyle(
      'holiday-ashura',
      Color(0xFFE8ECF1),
      Color(0xFF222A33),
    ),
    'july mass uprising day' => const StudentCardStyle(
      'holiday-july',
      Color(0xFFF8E8DD),
      Color(0xFF372621),
    ),
    'eid e miladunnabi' => const StudentCardStyle(
      'holiday-milad',
      Color(0xFFE2F5F0),
      Color(0xFF153337),
    ),
    'janmastami' || 'janmashtami' => const StudentCardStyle(
      'holiday-janmashtami',
      Color(0xFFE2E6FA),
      Color(0xFF25274A),
    ),
    'durga puja' => const StudentCardStyle(
      'holiday-durga',
      Color(0xFFFFE6BD),
      Color(0xFF45290F),
    ),
    'national revolution and solidarity day' => const StudentCardStyle(
      'holiday-solidarity',
      Color(0xFFE2EFF5),
      Color(0xFF21313C),
    ),
    'victory day' => const StudentCardStyle(
      'holiday-victory',
      Color(0xFFD4EFE4),
      Color(0xFF102F24),
    ),
    'christmas day' || 'christmas' => const StudentCardStyle(
      'holiday-christmas',
      Color(0xFFFBE0DF),
      Color(0xFF421C26),
    ),
    _ => const StudentCardStyle(
      'holiday-flowers',
      Color(0xFFFFE9E8),
      Color(0xFF302125),
    ),
  };
}

StudentCardStyle? studentCardStyle(StudentNotice notice) =>
    switch (notice.occasion) {
      StudentOccasion.afterClass => null,
      StudentOccasion.thursday => const StudentCardStyle(
        'thursday-adda',
        Color(0xFFFFF2D9),
        Color(0xFF29221D),
      ),
      StudentOccasion.friday => const StudentCardStyle(
        'friday-notes',
        Color(0xFFE2F4E9),
        Color(0xFF192B24),
      ),
      StudentOccasion.saturday => const StudentCardStyle(
        'saturday-kite',
        Color(0xFFE6F2FF),
        Color(0xFF192634),
      ),
      StudentOccasion.holiday => holidayCardStyle(notice.category),
    };

/// A quiet note for today, with an optional action from the message rules.
class StudentNoticeCard extends StatelessWidget {
  const StudentNoticeCard(this.notice, {super.key});

  final StudentNotice notice;

  @override
  Widget build(BuildContext context) {
    final colors = context.semantic;
    final style = studentCardStyle(notice);
    final action = notice.action;
    final badge = switch (notice.style) {
      StudentMessageStyle.normal => null,
      StudentMessageStyle.important => 'Update',
      StudentMessageStyle.celebration => 'Special',
    };

    return AmraustCard(
      color: notice.style == StudentMessageStyle.important
          ? colors.tint
          : style?.background(context),
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
      onTap: action == null
          ? null
          : () => openStudentMessageRoute(context, action),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badge != null) ...[
                  AmraustHighlighterLabel(label: badge),
                  const SizedBox(height: 8),
                ],
                Text(
                  notice.message.title,
                  style: AmraustText.style(
                    size: 18,
                    weight: FontWeight.w600,
                    height: 1.2,
                    color: colors.ink,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  notice.message.body,
                  style: AmraustText.style(
                    size: 15.5,
                    height: 1.35,
                    color: Color.lerp(colors.ink, colors.inkMuted, 0.65),
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    studentMessageActionLabel(action),
                    style: AmraustText.style(
                      size: 14,
                      weight: FontWeight.w600,
                      color: colors.action,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (style != null) ...[
            const SizedBox(width: 12),
            style.illustrationWidget(),
          ],
        ],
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
