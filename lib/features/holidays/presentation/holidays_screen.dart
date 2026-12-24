import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/section_header.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_theme.dart';
import '../../../design/tokens/app_tokens.dart';
import '../domain/holiday_models.dart';

enum _HolidayFilter { upcoming, all }

class HolidaysScreen extends ConsumerStatefulWidget {
  const HolidaysScreen({super.key});

  @override
  ConsumerState<HolidaysScreen> createState() => _HolidaysScreenState();
}

class _HolidaysScreenState extends ConsumerState<HolidaysScreen> {
  _HolidayFilter _filter = _HolidayFilter.upcoming;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final calendar = ref.watch(holidaysProvider).valueOrNull ??
        AustHolidayCalendar.defaultCalendar;
    final upcoming = calendar.upcoming(now);
    final next = calendar.nextHoliday(now);
    final items =
        _filter == _HolidayFilter.upcoming ? upcoming : calendar.holidays;
    final yearSuffix = calendar.year > 0 ? ' ${calendar.year}' : '';

    return Scaffold(
      appBar: AppBar(title: Text(calendar.title)),
      body: AdaptiveContent(
        maxWidth: 920,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xxl,
          ),
          children: [
            // Highlighted Next Holiday Spotlight Banner
            if (next != null) ...[
              _NextHolidaySpotlight(holiday: next, now: now),
              const SizedBox(height: AppSpacing.md),
            ],

            // Filter pills
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                ChoiceChip(
                  label: Text('Upcoming (${upcoming.length})'),
                  selected: _filter == _HolidayFilter.upcoming,
                  onSelected: (_) =>
                      setState(() => _filter = _HolidayFilter.upcoming),
                ),
                ChoiceChip(
                  label: Text('All$yearSuffix (${calendar.holidays.length})'),
                  selected: _filter == _HolidayFilter.all,
                  onSelected: (_) =>
                      setState(() => _filter = _HolidayFilter.all),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            SectionHeader(
              title: _filter == _HolidayFilter.upcoming
                  ? 'Upcoming Holidays'
                  : 'Complete$yearSuffix Holiday List',
              countLabel: '${items.length}',
            ),
            const SizedBox(height: AppSpacing.xs),

            AdaptiveTwoColumnList(
              spacing: AppSpacing.sm,
              children: [
                for (final holiday in items)
                  _HolidayCard(
                    holiday: holiday,
                    now: now,
                    isNext: next != null && next.id == holiday.id,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              '* Subject to the appearance of the Moon. Exact dates will be confirmed by official university notification.',
              style: context.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _NextHolidaySpotlight extends StatelessWidget {
  const _NextHolidaySpotlight({
    required this.holiday,
    required this.now,
  });

  final AustHoliday holiday;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ongoing = holiday.isOngoingOn(now);
    final days = holiday.daysUntil(now);
    final badgeText = ongoing
        ? 'Holiday Today'
        : (days == 0
            ? 'Today'
            : (days == 1 ? 'Tomorrow' : 'In $days days'));

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF05382B),
            Color(0xFF065F46),
            Color(0xFF0D9488),
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF065F46).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 62,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  holiday.monthShort,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFA7F3D0),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      holiday.dayBadge,
                      style: AppTheme.tabularNumbersStyle(
                        context.textTheme.titleLarge!.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          height: 1.05,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        'NEXT HOLIDAY',
                        style: context.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFFFDE68A),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          fontSize: 10,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      badgeText,
                      style: context.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFD1FAE5),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  holiday.name,
                  style: context.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${holiday.dateLabel} · ${holiday.dayLabel}',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFD1FAE5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HolidayCard extends StatelessWidget {
  const _HolidayCard({
    required this.holiday,
    required this.now,
    required this.isNext,
  });

  final AustHoliday holiday;
  final DateTime now;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final primary = context.colors.primary;
    final isPast = !holiday.isUpcomingOrOngoingAt(now);
    final days = holiday.daysUntil(now);

    return Opacity(
      opacity: isPast ? 0.62 : 1.0,
      child: AppCard(
        borderColor: isNext ? primary.withValues(alpha: 0.55) : null,
        color: isNext ? const Color(0xFFF2FBF7) : null,
        padding: const EdgeInsets.all(AppSpacing.sm + 4),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: isNext ? primary : semantic.subtleSurface,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: isNext ? primary : semantic.cardBorder,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    holiday.monthShort,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: isNext ? const Color(0xFFA7F3D0) : primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                      letterSpacing: 0.6,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        holiday.dayBadge,
                        style: AppTheme.tabularNumbersStyle(
                          context.textTheme.titleSmall!.copyWith(
                            color: isNext
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    holiday.name,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        holiday.dayLabel,
                        style: context.textTheme.bodySmall,
                      ),
                      if (holiday.durationDays > 1)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: semantic.successContainer,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            '${holiday.durationDays} days',
                            style: context.textTheme.labelSmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      if (holiday.subjectToMoon)
                        Text(
                          '* Moon',
                          style: context.textTheme.labelSmall?.copyWith(
                            color: semantic.warning,
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (!isPast) ...[
              const SizedBox(width: AppSpacing.xs),
              Text(
                days == 0 ? 'Today' : '${days}d',
                style: AppTheme.tabularNumbersStyle(
                  context.textTheme.labelMedium!.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
