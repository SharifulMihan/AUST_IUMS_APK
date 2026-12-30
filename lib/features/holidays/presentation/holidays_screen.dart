import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/schedule_sync.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../domain/holiday_models.dart';

class _MonthGroup {
  const _MonthGroup({
    required this.monthName,
    required this.holidays,
  });

  final String monthName;
  final List<AustHoliday> holidays;
}

/// Flat Amraust Holidays screen matching `25-holidays` (phone + 2-col tablet).
class HolidaysScreen extends ConsumerStatefulWidget {
  const HolidaysScreen({super.key});

  @override
  ConsumerState<HolidaysScreen> createState() => _HolidaysScreenState();
}

class _HolidaysScreenState extends ConsumerState<HolidaysScreen> {
  static const int _initialMonthsVisible = 5;
  bool _showAllMonths = false;

  List<_MonthGroup> _groupByMonth(List<AustHoliday> holidays) {
    final map = <String, List<AustHoliday>>{};
    final monthNames = <String, String>{};
    for (final h in holidays) {
      final key =
          '${h.startDate.year}-${h.startDate.month.toString().padLeft(2, '0')}';
      map.putIfAbsent(key, () => <AustHoliday>[]).add(h);
      monthNames[key] = DateFormat('MMMM').format(h.startDate);
    }
    return [
      for (final entry in map.entries)
        _MonthGroup(
          monthName: monthNames[entry.key]!,
          holidays: entry.value,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final calendar = ref.watch(holidaysProvider).valueOrNull ??
        HolidayCalendar.empty;
    final next = calendar.nextHoliday(now);
    final groups = _groupByMonth(calendar.holidays);
    final hasHidden = groups.length > _initialMonthsVisible;
    final visibleGroups = (!_showAllMonths && hasHidden)
        ? groups.take(_initialMonthsVisible).toList(growable: false)
        : groups;
    final hiddenGroups = (!_showAllMonths && hasHidden)
        ? groups.skip(_initialMonthsVisible).toList(growable: false)
        : const <_MonthGroup>[];
    final hasMoonNote = visibleGroups.any(
      (g) => g.holidays.any((h) => h.subjectToMoon),
    );

    final title =
        calendar.year > 0 ? 'Holidays ${calendar.year}' : calendar.title;
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        16,
        isLargeTablet ? 14 : 10,
      ),
      child: Row(
        children: [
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
          Expanded(
            child: Text(
              title,
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    final heroCard = next != null ? _NextHolidayHero(holiday: next, now: now) : null;

    final expandButton = hiddenGroups.isNotEmpty
        ? Padding(
            padding: const EdgeInsets.only(top: 14),
            child: AmraustButton(
              label: hiddenGroups.length == 1
                  ? 'Show ${hiddenGroups.first.monthName}'
                  : 'Show ${hiddenGroups.first.monthName} to ${hiddenGroups.last.monthName}',
              iconName: 'chevron-down',
              variant: AmraustButtonVariant.secondary,
              onPressed: () => setState(() => _showAllMonths = true),
            ),
          )
        : null;

    final footnote = hasMoonNote
        ? Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              'Dates marked "depends on the moon" are confirmed by official university notice.',
              style: AmraustText.rowSubtitle(color: semantic.inkMuted),
            ),
          )
        : null;

    Widget buildMonthGroup(_MonthGroup group, {required bool firstInColumn}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AmraustSectionTitle(
            title: group.monthName,
            topPadding: firstInColumn ? 0 : 20,
            horizontalPadding: 0,
          ),
          for (final holiday in group.holidays)
            _HolidayRow(holiday: holiday, now: now),
        ],
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            header,
            if (calendar.holidays.isEmpty && !ref.watch(holidaysProvider).isLoading)
              TextButton(onPressed: () => syncSchedules(context, ref), child: const Text('Connect to download the calendar')),
            Expanded(
              child: isLargeTablet
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        4,
                        AmraustSpacing.pageSide,
                        32,
                      ),
                      child: Builder(
                        builder: (_) {
                          final splitAt =
                              (visibleGroups.length <= 2)
                                  ? visibleGroups.length
                                  : (heroCard != null ? 2 : (visibleGroups.length / 2).ceil());
                          final leftGroups = visibleGroups.take(splitAt).toList();
                          final rightGroups = visibleGroups.skip(splitAt).toList();
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (heroCard != null) ...[
                                      heroCard,
                                      const SizedBox(height: 20),
                                    ],
                                    for (var i = 0; i < leftGroups.length; i++)
                                      buildMonthGroup(
                                        leftGroups[i],
                                        firstInColumn: i == 0 && heroCard == null,
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 28),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (var i = 0; i < rightGroups.length; i++)
                                      buildMonthGroup(
                                        rightGroups[i],
                                        firstInColumn: i == 0,
                                      ),
                                    ?expandButton,
                                    ?footnote,
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        4,
                        AmraustSpacing.pageSide,
                        32,
                      ),
                      child: AdaptiveContent(
                        maxWidth: 640,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ?heroCard,
                            for (var i = 0; i < visibleGroups.length; i++)
                              buildMonthGroup(
                                visibleGroups[i],
                                firstInColumn: i == 0 && heroCard == null,
                              ),
                            ?expandButton,
                            ?footnote,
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

class _NextHolidayHero extends StatelessWidget {
  const _NextHolidayHero({
    required this.holiday,
    required this.now,
  });

  final AustHoliday holiday;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final ongoing = holiday.isOngoingOn(now);
    final days = holiday.daysUntil(now);
    final startLabel = DateFormat('EEEE d MMMM').format(holiday.startDate);

    return AmraustCard(
      color: semantic.fill,
      radius: AmraustRadii.hero,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Next holiday',
                  style: AmraustText.style(
                    size: 16,
                    weight: FontWeight.w500,
                    height: 1.3,
                    color: semantic.onFillMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  holiday.name,
                  style: AmraustText.style(
                    size: 28,
                    weight: FontWeight.w700,
                    height: 1.12,
                    color: semantic.onFill,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  startLabel,
                  style: AmraustText.style(
                    size: 15.5,
                    weight: FontWeight.w500,
                    height: 1.3,
                    color: semantic.onFillMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Flexible(
            flex: 0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomRight,
                child: ongoing || days == 0
                    ? Text(
                        'Today',
                        style: AmraustText.style(
                          size: 32,
                          weight: FontWeight.w800,
                          width: 86,
                          height: 1.0,
                          color: semantic.onFill,
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '$days',
                            style: AmraustText.style(
                              size: 64,
                              weight: FontWeight.w800,
                              width: 84,
                              height: 0.88,
                              color: semantic.onFill,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            days == 1 ? 'day' : 'days',
                            style: AmraustText.style(
                              size: 18,
                              weight: FontWeight.w700,
                              height: 1.0,
                              color: semantic.onFill,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HolidayRow extends StatelessWidget {
  const _HolidayRow({
    required this.holiday,
    required this.now,
  });

  final AustHoliday holiday;
  final DateTime now;

  String _dayBadgeText() {
    final raw = holiday.dayBadge.trim().replaceAll('-', '–');
    if (raw.contains('–')) {
      return raw
          .split('–')
          .map((p) => p.replaceFirst(RegExp(r'^0+(?=\d)'), ''))
          .join('–');
    }
    return raw.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  }

  String? _subtitleText() {
    final isPast = !holiday.isUpcomingOrOngoingAt(now);
    if (isPast) {
      return holiday.subjectToMoon ? 'Depends on the moon' : null;
    }
    final ongoing = holiday.isOngoingOn(now);
    final days = holiday.daysUntil(now);
    if (ongoing || days == 0) {
      return holiday.subjectToMoon
          ? 'Today, depends on the moon'
          : 'Today';
    }
    if (days <= 60) {
      final prefix = days == 1 ? 'Tomorrow' : 'In $days days';
      return holiday.subjectToMoon ? '$prefix, depends on the moon' : prefix;
    }
    return holiday.subjectToMoon ? 'Depends on the moon' : null;
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isPast = !holiday.isUpcomingOrOngoingAt(now);
    final weekday = DateFormat('EEE').format(holiday.startDate);
    final subtitle = _subtitleText();

    return Opacity(
      opacity: isPast ? 0.55 : 1.0,
      child: AmraustRow(
        padding: const EdgeInsets.symmetric(vertical: 7),
        leading: AmraustLeadTile(
          primaryText: _dayBadgeText(),
          secondaryText: weekday,
          muted: isPast,
        ),
        title: holiday.name,
        subtitle: subtitle,
        trailing: holiday.durationDays > 1
            ? Text(
                '${holiday.durationDays} days off',
                style: AmraustText.style(
                  size: 15.5,
                  weight: FontWeight.w700,
                  height: 1.3,
                  color: isPast ? semantic.inkMuted : semantic.action,
                ),
              )
            : null,
      ),
    );
  }
}
