import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/grade_badge.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_theme.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../home/presentation/cgpa_pin_dialog.dart';
import '../../shared/domain/models/result_models.dart';

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key});

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  final Set<int> _expandedSemesters = <int>{0};
  bool _unlocking = false;
  bool _fingerprintUnlockAvailable = false;

  @override
  void initState() {
    super.initState();
    _refreshFingerprintHint();
  }

  Future<void> _refreshFingerprintHint() async {
    final biometrics = ref.read(biometricAuthServiceProvider);
    final hasBiometrics = await biometrics.hasEnrolledBiometrics();
    if (!mounted) return;
    if (!hasBiometrics) {
      if (_fingerprintUnlockAvailable) {
        setState(() => _fingerprintUnlockAvailable = false);
      }
      return;
    }

    final knownId =
        normalizeStudentAccountId(ref.read(profileProvider).valueOrNull?.id) ??
            normalizeStudentAccountId(ref.read(appSessionProvider).studentId) ??
            normalizeStudentAccountId(
              ref.read(appPreferencesProvider)?.lastStudentId,
            );
    var enabled = false;
    if (knownId != null) {
      final store = ref.read(cgpaPinStoreProvider);
      if (await store.hasPin(knownId)) {
        enabled = await store.isBiometricEnabled(knownId);
      }
    }
    if (!mounted) return;
    if (_fingerprintUnlockAvailable != enabled) {
      setState(() => _fingerprintUnlockAvailable = enabled);
    }
  }

  void _openWhatIfSheet(BuildContext context, AcademicResults results) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => _WhatIfCgpaSheet(
        currentCgpa: results.cgpa,
        completedCredits: results.completedCredits,
      ),
    );
  }

  Future<void> _unlockResults(BuildContext context) async {
    if (_unlocking) return;
    _unlocking = true;
    try {
      final studentId = await resolveCgpaAccountId(ref);
      if (!context.mounted) return;

      final store = ref.read(cgpaPinStoreProvider);
      final unlocked = await showCgpaPinModal(
        context: context,
        store: store,
        biometrics: ref.read(biometricAuthServiceProvider),
        studentId: studentId,
        onForgotPinReset: () async {
          await store.clearPin(studentId);
          await ref.read(appSessionProvider.notifier).signOut();
          if (context.mounted) {
            context.go('/login');
          }
        },
      );
      if (unlocked) {
        ref.read(cgpaUnlockedProvider.notifier).state = true;
      }
    } finally {
      _unlocking = false;
      if (mounted) {
        _refreshFingerprintHint();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isUnlocked = ref.watch(cgpaUnlockedProvider);
    final resultsAsync = ref.watch(resultsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic Results'),
        actions: [
          if (isUnlocked)
            IconButton(
              tooltip: 'Lock Results',
              onPressed: () {
                ref.read(cgpaUnlockedProvider.notifier).state = false;
                _refreshFingerprintHint();
              },
              icon: const Icon(Icons.lock_outline_rounded),
            ),
        ],
      ),
      body: !isUnlocked
          ? _LockedResultsView(
              fingerprintEnabled: _fingerprintUnlockAvailable,
              onUnlock: () => _unlockResults(context),
            )
          : resultsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(
                title: 'Could not load results',
                message: err.toString(),
                onRetry: () => ref.invalidate(resultsProvider),
                onOpenPortal: () => context.push('/portal'),
              ),
        data: (results) {
          final orderedChronological = results.semesters.reversed.toList();
          final chartSemesters =
              orderedChronological.where((s) => s.gpa > 0).toList();
          return AdaptiveContent(
            maxWidth: 940,
            child: RefreshIndicator(
              onRefresh: () async {
                requestForceRefreshScopes(
                  ref,
                  const <String>[
                    CachedIumsRepository.scopeResults,
                    CachedIumsRepository.scopeProfile,
                  ],
                );
                ref.invalidate(resultsProvider);
                ref.invalidate(profileProvider);
                await ref.read(resultsProvider.future);
              },
              child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xxl,
              ),
              children: [
                // Summary hero card
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Cumulative GPA',
                                  style: context.textTheme.labelMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  results.cgpa.toStringAsFixed(2),
                                  style: AppTheme.tabularNumbersStyle(
                                    context.textTheme.displaySmall!,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () => _openWhatIfSheet(context, results),
                            icon: const Icon(Icons.calculate_outlined, size: 18),
                            label: const Text('What-If'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          Chip(
                            avatar: Icon(
                              Icons.verified_outlined,
                              size: 16,
                              color: context.semantic.success,
                            ),
                            label: Text(results.standing),
                          ),
                          Chip(
                            label: Text(
                              '${results.completedCredits.toStringAsFixed(1)} / '
                              '${results.totalCredits.toStringAsFixed(0)} Credits',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Trend chart card
                if (chartSemesters.length >= 2) ...[
                  const SectionHeader(title: 'GPA Progression'),
                  const SizedBox(height: AppSpacing.xs),
                  AppCard(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    child: SizedBox(
                      height: 185,
                      child: _GpaTrendChart(semesters: chartSemesters),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                SectionHeader(
                  title: 'Semester Breakdown',
                  countLabel: '${results.semesters.length}',
                ),
                const SizedBox(height: AppSpacing.xs),

                for (var i = 0; i < results.semesters.length; i++) ...[
                  _SemesterCard(
                    semester: results.semesters[i],
                    expanded: _expandedSemesters.contains(i),
                    onToggle: () {
                      setState(() {
                        if (_expandedSemesters.contains(i)) {
                          _expandedSemesters.remove(i);
                        } else {
                          _expandedSemesters.add(i);
                        }
                      });
                    },
                  ),
                  if (i < results.semesters.length - 1)
                    const SizedBox(height: AppSpacing.sm),
                ],
              ],
            ),
            ),
          );
        },
      ),
    );
  }
}

class _GpaTrendChart extends StatelessWidget {
  const _GpaTrendChart({required this.semesters});

  final List<SemesterResult> semesters;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final secondary = context.colors.secondary;
    final border = context.semantic.cardBorder;

    final gpaSpots = <FlSpot>[
      for (var i = 0; i < semesters.length; i++)
        FlSpot(i.toDouble(), semesters[i].gpa),
    ];
    final cgpaSpots = <FlSpot>[
      for (var i = 0; i < semesters.length; i++)
        FlSpot(i.toDouble(), semesters[i].cumulativeCgpa),
    ];

    final lowestVal = [
      ...semesters.map((s) => s.gpa),
      ...semesters.map((s) => s.cumulativeCgpa),
    ].reduce((a, b) => a < b ? a : b);
    final dynamicMinY =
        (((lowestVal - 0.35).clamp(0.0, 2.5) * 2).floor() / 2.0);

    return LineChart(
      LineChartData(
        minY: dynamicMinY,
        maxY: 4.05,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: 0.5,
          getDrawingHorizontalLine: (_) => FlLine(
            color: border,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              interval: 0.5,
              getTitlesWidget: (val, _) {
                if (val > 4.0) return const SizedBox.shrink();
                return Text(
                  val.toStringAsFixed(1),
                  style: context.textTheme.labelSmall,
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              getTitlesWidget: (val, _) {
                final idx = val.round();
                if (idx < 0 || idx >= semesters.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    semesters[idx].shortLabel,
                    style: context.textTheme.labelSmall,
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: gpaSpots,
            isCurved: true,
            color: primary,
            barWidth: 3,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  primary.withValues(alpha: 0.22),
                  primary.withValues(alpha: 0.01),
                ],
              ),
            ),
          ),
          LineChartBarData(
            spots: cgpaSpots,
            isCurved: true,
            color: secondary,
            barWidth: 2,
            dashArray: const <int>[5, 4],
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }
}

class _SemesterCard extends StatelessWidget {
  const _SemesterCard({
    required this.semester,
    required this.expanded,
    required this.onToggle,
  });

  final SemesterResult semester;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          semester.semesterName,
                          style: context.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${semester.courses.length} courses · ${semester.credits.toStringAsFixed(1)} credits'
                          '${semester.isCalculatedLocally ? ' · Auto-calculated' : ''}',
                          style: context.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'GPA ${semester.gpa.toStringAsFixed(2)}',
                        style: AppTheme.tabularNumbersStyle(
                          context.textTheme.titleSmall!.copyWith(
                            color: context.colors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        'CGPA ${semester.cumulativeCgpa.toStringAsFixed(2)}',
                        style: AppTheme.tabularNumbersStyle(
                          context.textTheme.bodySmall!,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(color: semantic.cardBorder),
            for (var i = 0; i < semester.courses.length; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            semester.courses[i].courseCode,
                            style: context.textTheme.labelMedium?.copyWith(
                              color: context.colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            semester.courses[i].courseTitle,
                            style: context.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${semester.courses[i].credits.toStringAsFixed(1)} cr · GP ${semester.courses[i].gradePoint.toStringAsFixed(2)}',
                            style: AppTheme.tabularNumbersStyle(
                              context.textTheme.bodySmall!,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    GradeBadge(grade: semester.courses[i].gradeLetter),
                  ],
                ),
              ),
              if (i < semester.courses.length - 1)
                Divider(
                  color: semantic.cardBorder.withValues(alpha: 0.6),
                  indent: AppSpacing.md,
                  endIndent: AppSpacing.md,
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _WhatIfCgpaSheet extends StatefulWidget {
  const _WhatIfCgpaSheet({
    required this.currentCgpa,
    required this.completedCredits,
  });

  final double currentCgpa;
  final double completedCredits;

  @override
  State<_WhatIfCgpaSheet> createState() => _WhatIfCgpaSheetState();
}

class _WhatIfCgpaSheetState extends State<_WhatIfCgpaSheet> {
  final List<_EditableCourse> _planned = <_EditableCourse>[
    _EditableCourse(name: 'Theory Course 1', credits: 3.0, grade: 'A+'),
    _EditableCourse(name: 'Theory Course 2', credits: 3.0, grade: 'A'),
    _EditableCourse(name: 'Lab Course 1', credits: 1.5, grade: 'A+'),
  ];

  @override
  Widget build(BuildContext context) {
    final projected = CgpaCalculator.projectCgpa(
      currentCgpa: widget.currentCgpa,
      completedCredits: widget.completedCredits,
      plannedCourses: _planned
          .map(
            (e) => PlannedCourse(
              title: e.name,
              credits: e.credits,
              targetGradePoint: CgpaCalculator.gradePointForLetter(e.grade),
            ),
          )
          .toList(growable: false),
    );
    final diff = projected - widget.currentCgpa;
    final semantic = context.semantic;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'What-If CGPA Calculator',
              style: context.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Simulate expected grades for your current semester.',
              style: context.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              color: semantic.subtleSurface,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Projected CGPA',
                          style: context.textTheme.labelMedium,
                        ),
                        Text(
                          projected.toStringAsFixed(2),
                          style: AppTheme.tabularNumbersStyle(
                            context.textTheme.displaySmall!,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: diff >= 0
                          ? semantic.successContainer
                          : semantic.warningContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      '${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(2)}',
                      style: AppTheme.tabularNumbersStyle(
                        context.textTheme.labelLarge!.copyWith(
                          color: diff >= 0 ? semantic.success : semantic.warning,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            for (var i = 0; i < _planned.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _planned[i].name,
                      style: context.textTheme.titleSmall,
                    ),
                  ),
                  DropdownButton<double>(
                    value: _planned[i].credits,
                    underline: const SizedBox.shrink(),
                    items: const <double>[1.5, 2.0, 3.0, 4.0]
                        .map(
                          (cr) => DropdownMenuItem<double>(
                            value: cr,
                            child: Text('${cr.toStringAsFixed(1)} cr'),
                          ),
                        )
                        .toList(),
                    onChanged: (cr) {
                      if (cr != null) {
                        setState(() => _planned[i].credits = cr);
                      }
                    },
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  DropdownButton<String>(
                    value: _planned[i].grade,
                    underline: const SizedBox.shrink(),
                    items: CgpaCalculator.austScale.keys
                        .map(
                          (g) => DropdownMenuItem<String>(
                            value: g,
                            child: Text(g),
                          ),
                        )
                        .toList(),
                    onChanged: (g) {
                      if (g != null) {
                        setState(() => _planned[i].grade = g);
                      }
                    },
                  ),
                  IconButton(
                    tooltip: 'Remove course',
                    onPressed: _planned.length > 1
                        ? () => setState(() => _planned.removeAt(i))
                        : null,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              if (i < _planned.length - 1) const Divider(),
            ],
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _planned.add(
                    _EditableCourse(
                      name: 'Course ${_planned.length + 1}',
                      credits: 3.0,
                      grade: 'A',
                    ),
                  );
                });
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Course'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditableCourse {
  _EditableCourse({
    required this.name,
    required this.credits,
    required this.grade,
  });

  final String name;
  double credits;
  String grade;
}

class _LockedResultsView extends StatelessWidget {
  const _LockedResultsView({
    required this.onUnlock,
    this.fingerprintEnabled = false,
  });

  final VoidCallback onUnlock;
  final bool fingerprintEnabled;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final primary = context.colors.primary;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: AppCard(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: semantic.successContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_person_outlined,
                  size: 36,
                  color: primary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Results Protected',
                style: context.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                fingerprintEnabled
                    ? 'Unlock with your 4-digit PIN or Fingerprint to view your CGPA and semester grades.'
                    : 'Unlock with your 4-digit PIN to view your CGPA and semester grades.',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.textTheme.bodySmall?.color,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: onUnlock,
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Unlock Results'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
