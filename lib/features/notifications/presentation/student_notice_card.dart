import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../domain/student_messages.dart';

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
