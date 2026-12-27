import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/iums_endpoints.dart';
import '../../../core/network/notice_links.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/notice_models.dart';

/// Extracts `(day, monthShort)` for a notice's lead date tile, or falls back
/// gracefully when no parseable date exists.
(String day, String month) noticeLeadDateParts(NoticeItem notice) {
  final dt =
      notice.publishedAt ?? NoticeItem.parsePublishedDate(notice.publishedAtLabel);
  if (dt != null) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return ('${dt.day}', months[dt.month - 1]);
  }
  final fallback = notice.publishedAtLabel.trim();
  if (fallback.isEmpty) return ('—', '');
  final parts = fallback.split(RegExp(r'\s+'));
  if (parts.length >= 2) {
    final shortMonth =
        parts[1].length > 3 ? parts[1].substring(0, 3) : parts[1];
    return (parts[0], shortMonth);
  }
  return (fallback.length > 4 ? 'New' : fallback, '');
}

Future<void> openNoticeOnAustEdu(
  BuildContext context,
  NoticeItem notice,
) async {
  final target = (notice.url ?? '').trim().isNotEmpty
      ? notice.url!.trim()
      : IumsEndpoints.officialNoticeUrl;
  final uri = NoticeLinks.parse(target);
  if (uri == null || NoticeLinks.isPdf(uri) || !NoticeLinks.isAust(uri)) {
    if (uri != null && await NoticeLinks.open(uri)) return;
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open this link. Check the address or your browser.',
          ),
        ),
      );
    }
    return;
  }
  final encodedUrl = Uri.encodeQueryComponent(uri.toString());
  final encodedTitle = Uri.encodeQueryComponent('AUST Notice');
  context.push('/portal?url=$encodedUrl&title=$encodedTitle');
}

/// Reusable Amraust notice detail view rendered inside [NoticeDetailScreen] on
/// phones and inside the right split pane of [NoticesScreen] on tablets.
class AmraustNoticeDetailView extends StatelessWidget {
  const AmraustNoticeDetailView({
    required this.notice,
    super.key,
    this.onDarkCard = false,
  });

  final NoticeItem notice;
  final bool onDarkCard;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final (day, month) = noticeLeadDateParts(notice);
    final rawExcerpt = notice.body.trim().isNotEmpty
        ? notice.body.trim()
        : notice.summary.trim();
    final hasDistinctExcerpt = rawExcerpt.isNotEmpty &&
        rawExcerpt.toLowerCase() != notice.title.trim().toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AmraustLeadTile(
              primaryText: day,
              secondaryText: month,
              onDarkCard: onDarkCard,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                '${notice.categoryLabel} notice\nfrom aust.edu',
                style: AmraustText.style(
                  size: 15.5,
                  weight: FontWeight.w500,
                  height: 1.35,
                  color: semantic.inkMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          notice.title,
          style: AmraustText.style(
            size: 30,
            weight: FontWeight.w700,
            height: 1.18,
            color: semantic.ink,
          ),
        ),
        const SizedBox(height: 16),
        if (hasDistinctExcerpt) ...[
          Text(
            rawExcerpt,
            style: AmraustText.style(
              size: 18,
              weight: FontWeight.w400,
              height: 1.52,
              color: semantic.ink,
            ),
          ),
          const SizedBox(height: 14),
        ],
        Text(
          'Full notice details and attachments are on aust.edu.',
          style: AmraustText.style(
            size: 15.5,
            weight: FontWeight.w400,
            height: 1.48,
            color: semantic.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// Phone detail page matching `24-notice-detail`.
class NoticeDetailScreen extends StatelessWidget {
  const NoticeDetailScreen({
    required this.notice,
    super.key,
  });

  final NoticeItem notice;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                isLargeTablet ? 20 : 10,
                16,
                10,
              ),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Back',
                    child: Tooltip(
                      message: 'Back',
                      child: InkWell(
                        onTap: () => Navigator.of(context).maybePop(),
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: AmraustSizes.touchMin,
                          height: AmraustSizes.touchMin,
                          child: Center(
                            child: AmraustIcon(
                              'back',
                              size: 24,
                              color: semantic.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Notice',
                      style: AmraustText.pageTitle(
                        isTablet: isLargeTablet,
                        color: semantic.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AmraustSpacing.pageSide,
                  10,
                  AmraustSpacing.pageSide,
                  20,
                ),
                child: AmraustNoticeDetailView(notice: notice),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AmraustSpacing.pageSide,
                12,
                AmraustSpacing.pageSide,
                24,
              ),
              child: AmraustButton(
                label: 'Read full notice on aust.edu',
                iconName: 'open-link',
                variant: AmraustButtonVariant.secondary,
                onPressed: () => openNoticeOnAustEdu(context, notice),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
