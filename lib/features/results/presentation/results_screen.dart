import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/collapsible_section.dart';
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
  final Set<String> _expandedSemesters = <String>{};
  bool _unlocking = false;
  bool _fingerprintUnlockAvailable = false;

  String _semesterKey(SemesterResult semester, int index) {
    if (semester.semesterIdNumber > 0) {
      return 'id:${semester.semesterIdNumber}';
    }
    return '${semester.semesterName}#$index';
  }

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

  void _openCgpaCalculatorSheet(BuildContext context, AcademicResults results) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => _CgpaCalculatorSheet(results: results),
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
    ref.listen<bool>(cgpaUnlockedProvider, (_, next) {
      if (!next && _expandedSemesters.isNotEmpty) {
        setState(_expandedSemesters.clear);
      }
    });
    ref.listen<int>(appSessionProvider.select((s) => s.sessionRevision),
        (prev, next) {
      if (prev != next && _expandedSemesters.isNotEmpty) {
        setState(_expandedSemesters.clear);
      }
    });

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
                if (_expandedSemesters.isNotEmpty) {
                  setState(_expandedSemesters.clear);
                }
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
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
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
                            FilledButton.tonalIcon(
                              onPressed: () =>
                                  _openCgpaCalculatorSheet(context, results),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                minimumSize: const Size(0, 40),
                              ),
                              icon: const Icon(Icons.calculate_outlined, size: 18),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('CGPA Calculator'),
                              ),
                            ),
                          ],
                        ),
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
                  Builder(
                    builder: (_) {
                      final key = _semesterKey(results.semesters[i], i);
                      return _SemesterCard(
                        semester: results.semesters[i],
                        expanded: _expandedSemesters.contains(key),
                        onToggle: () {
                          setState(() {
                            if (_expandedSemesters.contains(key)) {
                              _expandedSemesters.remove(key);
                            } else {
                              _expandedSemesters.add(key);
                            }
                          });
                        },
                      );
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
    final hasCourses = semester.courses.isNotEmpty;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            onTap: hasCourses ? onToggle : null,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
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
                              '${semester.courses.length} ${semester.courses.length == 1 ? 'course' : 'courses'} · ${semester.credits.toStringAsFixed(1)} credits'
                              '${semester.isCalculatedLocally ? ' · Auto-calculated' : ''}',
                              style: context.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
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
                    ],
                  ),
                  if (hasCourses) ...[
                    const SizedBox(height: AppSpacing.sm),
                    DetailTogglePill(expanded: expanded),
                  ],
                ],
              ),
            ),
          ),
          if (hasCourses)
            CollapsibleSection(
              expanded: expanded,
              builder: (context) => Column(
                children: [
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
                                  style:
                                      context.textTheme.labelMedium?.copyWith(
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
              ),
            ),
        ],
      ),
    );
  }
}

class _CgpaCalculatorSheet extends StatefulWidget {
  const _CgpaCalculatorSheet({required this.results});

  final AcademicResults results;

  @override
  State<_CgpaCalculatorSheet> createState() => _CgpaCalculatorSheetState();
}

class _CgpaCalculatorSheetState extends State<_CgpaCalculatorSheet> {
  static const List<double> _standardCredits = <double>[
    0.75,
    1.0,
    1.5,
    2.0,
    3.0,
    4.0,
  ];

  SemesterResult? _sourceSemester;
  late List<_EditableCourse> _initialCourses;
  late List<_EditableCourse> _courses;

  @override
  void initState() {
    super.initState();
    for (final sem in widget.results.semesters) {
      if (sem.courses.isNotEmpty) {
        _sourceSemester = sem;
        break;
      }
    }

    if (_sourceSemester != null) {
      _initialCourses = _sourceSemester!.courses
          .map(
            (c) => _EditableCourse(
              code: c.courseCode,
              name: c.courseTitle,
              credits: c.credits > 0 ? c.credits : 3.0,
              grade: CgpaCalculator.isPublishedGrade(c.gradeLetter)
                  ? c.gradeLetter.trim().toUpperCase()
                  : (c.gradePoint > 0
                      ? CgpaCalculator.nearestLetterForGradePoint(c.gradePoint)
                      : 'A'),
            ),
          )
          .toList(growable: false);
    } else {
      _initialCourses = <_EditableCourse>[
        _EditableCourse(code: '', name: 'Theory Course 1', credits: 3.0, grade: 'A'),
        _EditableCourse(code: '', name: 'Theory Course 2', credits: 3.0, grade: 'A'),
        _EditableCourse(code: '', name: 'Theory Course 3', credits: 3.0, grade: 'A'),
        _EditableCourse(code: '', name: 'Theory Course 4', credits: 3.0, grade: 'A'),
        _EditableCourse(code: '', name: 'Theory Course 5', credits: 3.0, grade: 'A'),
        _EditableCourse(code: '', name: 'Lab Course 1', credits: 1.5, grade: 'A'),
        _EditableCourse(code: '', name: 'Lab Course 2', credits: 1.5, grade: 'A'),
        _EditableCourse(code: '', name: 'Lab Course 3', credits: 1.5, grade: 'A'),
        _EditableCourse(code: '', name: 'Lab Course 4', credits: 1.5, grade: 'A'),
      ];
    }
    _courses = _initialCourses.map((c) => c.copy()).toList(growable: true);
  }

  bool get _isModified {
    if (_courses.length != _initialCourses.length) return true;
    for (var i = 0; i < _courses.length; i++) {
      final a = _courses[i];
      final b = _initialCourses[i];
      if (a.code != b.code ||
          a.name != b.name ||
          a.credits != b.credits ||
          a.grade != b.grade) {
        return true;
      }
    }
    return false;
  }

  void _resetCourses() {
    setState(() {
      _courses = _initialCourses.map((c) => c.copy()).toList(growable: true);
    });
  }

  static String _formatCreditNumber(double cr) {
    if ((cr * 100).round() % 10 != 0) {
      return cr.toStringAsFixed(2);
    }
    return cr.toStringAsFixed(1);
  }

  static List<double> _creditOptionsFor(double current) {
    final opts = <double>[..._standardCredits];
    if (!opts.any((v) => (v - current).abs() < 0.001)) {
      opts.add(current);
      opts.sort();
    }
    return opts;
  }

  @override
  Widget build(BuildContext context) {
    final planned = _courses
        .map(
          (e) => PlannedCourse(
            title: e.name,
            credits: e.credits,
            targetGradePoint: CgpaCalculator.gradePointForLetter(e.grade),
          ),
        )
        .toList(growable: false);

    final projected = CgpaCalculator.projectCgpa(
      currentCgpa: widget.results.cgpa,
      completedCredits: widget.results.completedCredits,
      plannedCourses: planned,
    );
    final semGpa = CgpaCalculator.semesterGpa(planned);
    final totalPlannedCredits =
        planned.fold<double>(0.0, (sum, c) => sum + c.credits);
    final diff = projected - widget.results.cgpa;
    final semantic = context.semantic;
    final primary = context.colors.primary;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.84;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'CGPA Calculator',
                    style: context.textTheme.titleLarge,
                  ),
                ),
                TextButton.icon(
                  onPressed: _isModified ? _resetCourses : null,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Reset'),
                ),
              ],
            ),
            Text(
              _sourceSemester != null
                  ? '${_courses.length} courses pre-filled from ${_sourceSemester!.shortLabel} · Change grades to update CGPA'
                  : 'Adjust subject grades to see your updated CGPA',
              style: context.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              color: semantic.subtleSurface,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Updated CGPA',
                          style: context.textTheme.labelMedium,
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              projected.toStringAsFixed(2),
                              style: AppTheme.tabularNumbersStyle(
                                context.textTheme.displaySmall!,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: diff >= 0
                                    ? semantic.successContainer
                                    : semantic.warningContainer,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Text(
                                '${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(2)}',
                                style: AppTheme.tabularNumbersStyle(
                                  context.textTheme.labelMedium!.copyWith(
                                    color: diff >= 0
                                        ? semantic.success
                                        : semantic.warning,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Current: ${widget.results.cgpa.toStringAsFixed(2)}',
                          style: AppTheme.tabularNumbersStyle(
                            context.textTheme.bodySmall!,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Semester GPA',
                        style: context.textTheme.labelSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        semGpa.toStringAsFixed(2),
                        style: AppTheme.tabularNumbersStyle(
                          context.textTheme.titleLarge!.copyWith(
                            color: primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${_formatCreditNumber(totalPlannedCredits)} cr',
                        style: AppTheme.tabularNumbersStyle(
                          context.textTheme.bodySmall!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _courses.length + 1,
                separatorBuilder: (_, idx) => idx < _courses.length - 1
                    ? const Divider()
                    : const SizedBox(height: AppSpacing.xs),
                itemBuilder: (context, i) {
                  if (i == _courses.length) {
                    return Padding(
                      padding: const EdgeInsets.only(
                        top: AppSpacing.xs,
                        bottom: AppSpacing.xs,
                      ),
                      child: OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            _courses.add(
                              _EditableCourse(
                                code: '',
                                name: 'Course ${_courses.length + 1}',
                                credits: 3.0,
                                grade: 'A',
                              ),
                            );
                          });
                        },
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add Course'),
                      ),
                    );
                  }

                  final course = _courses[i];
                  final creditOptions = _creditOptionsFor(course.credits);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (course.code.isNotEmpty)
                                Text(
                                  course.code,
                                  style: context.textTheme.labelMedium?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              Text(
                                course.name,
                                style: course.code.isNotEmpty
                                    ? context.textTheme.bodySmall
                                    : context.textTheme.titleSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              DropdownButton<double>(
                                value: course.credits,
                                isDense: true,
                                isExpanded: true,
                                underline: const SizedBox.shrink(),
                                style: AppTheme.tabularNumbersStyle(
                                  context.textTheme.labelMedium!,
                                ),
                                selectedItemBuilder: (context) => creditOptions
                                    .map(
                                      (cr) => Align(
                                        alignment: Alignment.centerLeft,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            '${_formatCreditNumber(cr)} cr',
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(growable: false),
                                items: creditOptions
                                    .map(
                                      (cr) => DropdownMenuItem<double>(
                                        value: cr,
                                        child: Text(
                                          '${_formatCreditNumber(cr)} cr',
                                        ),
                                      ),
                                    )
                                    .toList(growable: false),
                                onChanged: (cr) {
                                  if (cr != null) {
                                    setState(() => course.credits = cr);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        DropdownButton<String>(
                          value: course.grade,
                          isDense: true,
                          underline: const SizedBox.shrink(),
                          style: AppTheme.tabularNumbersStyle(
                            context.textTheme.labelLarge!,
                          ),
                          items: CgpaCalculator.austScale.entries
                              .map(
                                (entry) => DropdownMenuItem<String>(
                                  value: entry.key,
                                  child: Text(
                                    '${entry.value.toStringAsFixed(2)} (${entry.key})',
                                  ),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (g) {
                            if (g != null) {
                              setState(() => course.grade = g);
                            }
                          },
                        ),
                        IconButton(
                          tooltip: 'Remove course',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: _courses.length > 1
                              ? () => setState(() => _courses.removeAt(i))
                              : null,
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditableCourse {
  _EditableCourse({
    required this.code,
    required this.name,
    required this.credits,
    required this.grade,
  });

  final String code;
  final String name;
  double credits;
  String grade;

  _EditableCourse copy() => _EditableCourse(
        code: code,
        name: name,
        credits: credits,
        grade: grade,
      );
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
