import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/storage/cgpa_pin_store.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../home/presentation/cgpa_pin_dialog.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../shared/domain/models/result_models.dart';
import 'cgpa_calculator_screen.dart';
import 'semester_detail_screen.dart';

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key, this.showBackButton = false});

  final bool showBackButton;

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  ({
    String studentId,
    bool hasExistingPin,
    bool hasBiometrics,
    bool biometricEnabled,
  })? _pinState;
  bool _loadingPinState = false;
  String? _pinError;
  int _pinLoadToken = 0;

  @override
  void initState() {
    super.initState();
    _loadPinState(notify: false);
  }

  Future<void> _loadPinState({bool notify = true}) async {
    if (_loadingPinState) return;
    final token = ++_pinLoadToken;
    if (notify && mounted) {
      setState(() {
        _loadingPinState = true;
        _pinError = null;
      });
    } else {
      _loadingPinState = true;
    }
    try {
      final studentId = await resolveCgpaAccountId(ref);
      final store = ref.read(cgpaPinStoreProvider);
      final biometrics = ref.read(biometricAuthServiceProvider);
      final hasPin = await store.hasPin(studentId);
      final biometricEnabled =
          hasPin ? await store.isBiometricEnabled(studentId) : false;

      if (!mounted || token != _pinLoadToken) return;
      setState(() {
        _pinState = (
          studentId: studentId,
          hasExistingPin: hasPin,
          hasBiometrics: _pinState?.hasBiometrics ?? false,
          biometricEnabled: biometricEnabled,
        );
        _loadingPinState = false;
      });

      final hasBiometrics = await biometrics.hasEnrolledBiometrics();
      if (!mounted || token != _pinLoadToken) return;
      if (_pinState?.hasBiometrics != hasBiometrics) {
        setState(() {
          _pinState = (
            studentId: studentId,
            hasExistingPin: hasPin,
            hasBiometrics: hasBiometrics,
            biometricEnabled: biometricEnabled,
          );
        });
      }
    } catch (error) {
      if (!mounted || token != _pinLoadToken) return;
      setState(() {
        _pinState = null;
        _pinError = error is CgpaPinPersistenceException
            ? error.message
            : 'Could not check your CGPA PIN.';
        _loadingPinState = false;
      });
    }
  }

  String _dottedShortLabel(String raw) {
    return raw.trim().replaceAll('-', '.');
  }

  void _openCalculator(BuildContext context, AcademicResults results) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (_, ref, _) => CgpaCalculatorScreen(
            results: results,
            routine: ref.watch(selectedRoutineProvider).valueOrNull ?? const [],
          ),
        ),
      ),
    );
  }

  void _openSemesterDetail(BuildContext context, SemesterResult semester) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SemesterDetailScreen(semester: semester),
      ),
    );
  }

  String _creditsText(double value) {
    if ((value * 100).round() % 10 != 0) return value.toStringAsFixed(2);
    if ((value * 10).round() % 10 != 0) return value.toStringAsFixed(1);
    return value.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(cgpaUnlockedProvider, (prev, next) {
      if (!next && (prev == true || _pinState == null)) {
        _loadPinState();
      }
    });
    ref.listen<int>(appSessionProvider.select((s) => s.sessionRevision), (
      prev,
      next,
    ) {
      if (prev != next) {
        _pinState = null;
        _loadPinState();
      }
    });

    final isUnlocked = ref.watch(cgpaUnlockedProvider);
    final pinStore = ref.watch(cgpaPinStoreProvider);
    final demoPinHint =
        pinStore is DemoCgpaPinStore ? pinStore.currentDemoPin : null;
    final resultsAsync = ref.watch(resultsProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isTablet = context.isTablet;
    final isLargeTablet = context.isLargeTablet;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        widget.showBackButton ? 8 : AmraustSpacing.pageSide,
        isLargeTablet ? 18 : 12,
        12,
        14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.showBackButton) ...[
            IconButton(
              tooltip: 'Back',
              icon: AmraustIcon('back', size: 24, color: semantic.ink),
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/home');
                }
              },
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              'Results',
              style: AmraustText.tabTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
          if (isUnlocked)
            Semantics(
              button: true,
              label: 'Lock results',
              child: Tooltip(
                message: 'Lock Results',
                child: InkWell(
                  onTap: () {
                    ref.read(cgpaUnlockedProvider.notifier).state = false;
                  },
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: AmraustSizes.touchMin,
                    height: AmraustSizes.touchMin,
                    child: Center(
                      child: AmraustIcon('lock', size: 24, color: semantic.ink),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (!isUnlocked) {
      final state = _pinState;
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(
                child: state == null
                    ? Center(
                        child: _pinError == null
                            ? const CircularProgressIndicator()
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_pinError!, textAlign: TextAlign.center),
                                  TextButton(
                                    onPressed: _loadPinState,
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                      )
                    : Center(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: isLargeTablet ? 40 : 24,
                            vertical: 16,
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: isLargeTablet ? 860 : 420,
                            ),
                            child: AmraustPinFlowView(
                              store: pinStore,
                              biometrics: ref.read(
                                biometricAuthServiceProvider,
                              ),
                              studentId: state.studentId,
                              hasBiometrics: state.hasBiometrics,
                              hasExistingPin: state.hasExistingPin,
                              biometricEnabled: state.biometricEnabled,
                              embeddedInPage: true,
                              onDarkSurface: false,
                              demoPinHint: demoPinHint,
                              onUnlocked: (_) {
                                ref.read(cgpaUnlockedProvider.notifier).state =
                                    true;
                              },
                              onForgotPinReset: demoPinHint != null
                                  ? null
                                  : () async {
                                      await ref
                                          .read(cgpaPinStoreProvider)
                                          .clearPin(state.studentId);
                                      await ref
                                          .read(appSessionProvider.notifier)
                                          .signOut();
                                      if (context.mounted) {
                                        context.go('/login');
                                      }
                                    },
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: resultsAsync.when(
          loading: () => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              const Expanded(child: Center(child: CircularProgressIndicator())),
            ],
          ),
          error: (err, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(
                child: ErrorStateView(
                  title: 'IUMS is not responding',
                  message:
                      'Your results could not load. Your routine, quizzes and holidays still work offline.',
                  retryLabel: 'Try again',
                  onRetry: () => ref.invalidate(resultsProvider),
                  showOpenPortalAction: true,
                  onOpenPortal: () => context.push('/portal'),
                ),
              ),
            ],
          ),
          data: (results) {
            final cgpaCard = AmraustCard(
              color: isDark ? semantic.card : semantic.tint,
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
                          'CGPA',
                          style: AmraustText.style(
                            size: 15.5,
                            weight: FontWeight.w600,
                            height: 1.3,
                            color: semantic.ink,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            results.cgpa.toStringAsFixed(2),
                            style: AmraustText.style(
                              size: 78,
                              weight: FontWeight.w800,
                              width: 84,
                              height: 0.95,
                              letterSpacing: -2,
                              color: semantic.action,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            results.standing,
                            textAlign: TextAlign.end,
                            style: AmraustText.style(
                              size: 15.5,
                              weight: FontWeight.w600,
                              height: 1.3,
                              color: semantic.ink,
                            ),
                          ),
                          Text(
                            '${results.completedCredits.toStringAsFixed(1)} of ${results.totalCredits.toStringAsFixed(0)} credits',
                            textAlign: TextAlign.end,
                            style: AmraustText.style(
                              size: 15,
                              weight: FontWeight.w400,
                              height: 1.3,
                              color: semantic.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );

            final calcButton = AmraustButton(
              label: 'Try grades in the calculator',
              iconName: 'calculator',
              variant: AmraustButtonVariant.primary,
              onPressed: () => _openCalculator(context, results),
            );

            final chartSection = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 24, bottom: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(
                          'GPA by semester',
                          style: AmraustText.sectionTitle(color: semantic.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Out of 4.00',
                        style: AmraustText.style(
                          size: 15,
                          weight: FontWeight.w400,
                          height: 1.3,
                          color: semantic.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                _SemesterBarChart(
                  semesters: results.semesters,
                  currentSlotLabel: profile != null &&
                          profile.year > 0 &&
                          profile.academicSemester > 0
                      ? '${profile.year}.${profile.academicSemester}'
                      : null,
                ),
              ],
            );

            final currentTermLabel = profile != null &&
                    profile.year > 0 &&
                    profile.academicSemester > 0
                ? '${profile.year}.${profile.academicSemester}'
                : null;
            final publishedLabels = results.semesters
                .map((s) => _dottedShortLabel(s.shortLabel))
                .toSet();
            final showInProgressRow = currentTermLabel != null &&
                !publishedLabels.contains(currentTermLabel);

            final semestersSection = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AmraustSectionTitle(
                  title: 'Semesters',
                  horizontalPadding:
                      isLargeTablet ? 0 : AmraustSpacing.pageSide,
                  topPadding: isLargeTablet ? 0 : AmraustSpacing.sectionTop,
                ),
                if (showInProgressRow)
                  AmraustRow(
                    title: 'Current semester',
                    subtitle: 'In progress',
                    padding: EdgeInsets.symmetric(
                      horizontal: isLargeTablet ? 0 : AmraustSpacing.pageSide,
                      vertical: AmraustSpacing.rowVertical,
                    ),
                    leading: AmraustLeadTile(
                      primaryText: currentTermLabel,
                      secondaryText: 'now',
                      highlighted: true,
                    ),
                  ),
                for (final sem in results.semesters)
                  AmraustRow(
                    title: sem.semesterName,
                    subtitle:
                        '${sem.courses.length} ${sem.courses.length == 1 ? 'course' : 'courses'}, ${_creditsText(sem.credits)} credits',
                    padding: EdgeInsets.symmetric(
                      horizontal: isLargeTablet ? 0 : AmraustSpacing.pageSide,
                      vertical: AmraustSpacing.rowVertical,
                    ),
                    borderRadius: BorderRadius.circular(AmraustRadii.tile),
                    leading: AmraustLeadTile(
                      primaryText: _dottedShortLabel(sem.shortLabel),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              sem.gpa.toStringAsFixed(2),
                              style: AmraustText.style(
                                size: 21,
                                weight: FontWeight.w800,
                                width: 88,
                                height: 1.15,
                                color: semantic.ink,
                              ).copyWith(
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              'GPA',
                              style: AmraustText.style(
                                size: 11.5,
                                weight: FontWeight.w600,
                                height: 1.1,
                                color: semantic.inkMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        AmraustIcon(
                          'chevron-right',
                          size: 18,
                          color: semantic.inkMuted,
                        ),
                      ],
                    ),
                    onTap: () => _openSemesterDetail(context, sem),
                  ),
              ],
            );

            Future<void> onRefresh() async {
              requestForceRefreshScopes(ref, const <String>[
                CachedIumsRepository.scopeResults,
                CachedIumsRepository.scopeProfile,
              ]);
              ref.invalidate(resultsProvider);
              ref.invalidate(profileProvider);
              await ref.read(resultsProvider.future);
            }

            if (isLargeTablet) {
              return RefreshIndicator(
                onRefresh: onRefresh,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AmraustSpacing.pageSide,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  cgpaCard,
                                  const SizedBox(height: 12),
                                  calcButton,
                                  chartSection,
                                ],
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(flex: 5, child: semestersSection),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            final singleCol = SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AmraustSpacing.pageSide,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cgpaCard,
                        const SizedBox(height: 12),
                        calcButton,
                        chartSection,
                      ],
                    ),
                  ),
                  semestersSection,
                ],
              ),
            );

            return RefreshIndicator(
              onRefresh: onRefresh,
              child: isTablet
                  ? Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: singleCol,
                      ),
                    )
                  : singleCol,
            );
          },
        ),
      ),
    );
  }
}

class _SemesterBarChart extends StatelessWidget {
  const _SemesterBarChart({required this.semesters, this.currentSlotLabel});

  final List<SemesterResult> semesters;
  final String? currentSlotLabel;

  static const List<String> _defaultSlots = <String>[
    '1.1',
    '1.2',
    '2.1',
    '2.2',
    '3.1',
    '3.2',
    '4.1',
    '4.2',
  ];

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final gpaBySlot = <String, double>{};
    for (final s in semesters) {
      final key = s.shortLabel.trim().replaceAll('-', '.');
      if (s.gpa > 0) gpaBySlot[key] = s.gpa;
    }

    final slots = <String>[..._defaultSlots];
    for (final key in gpaBySlot.keys) {
      if (!slots.contains(key)) slots.add(key);
    }

    const barMaxHeight = 88.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < slots.length; i++) ...[
          Expanded(
            child: _BarSlot(
              label: slots[i],
              gpa: gpaBySlot[slots[i]],
              isCurrent: slots[i] == currentSlotLabel,
              maxBarHeight: barMaxHeight,
              fillColor: semantic.fill,
              emptyColor: semantic.tint,
            ),
          ),
          if (i < slots.length - 1) const SizedBox(width: 7),
        ],
      ],
    );
  }
}

class _BarSlot extends StatelessWidget {
  const _BarSlot({
    required this.label,
    required this.gpa,
    required this.isCurrent,
    required this.maxBarHeight,
    required this.fillColor,
    required this.emptyColor,
  });

  final String label;
  final double? gpa;
  final bool isCurrent;
  final double maxBarHeight;
  final Color fillColor;
  final Color emptyColor;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final hasGpa = gpa != null && gpa! > 0;
    final height =
        hasGpa ? (gpa! / 4.0).clamp(0.18, 1.0) * maxBarHeight : maxBarHeight;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: maxBarHeight + 24,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (hasGpa)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    gpa!.toStringAsFixed(2),
                    maxLines: 1,
                    style: AmraustText.style(
                      size: 13.5,
                      weight: FontWeight.w700,
                      width: 86,
                      height: 1.4,
                      color: semantic.ink,
                    ),
                  ),
                ),
              Container(
                width: double.infinity,
                height: height,
                decoration: BoxDecoration(
                  color: hasGpa ? fillColor : emptyColor,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: AmraustText.style(
              size: 14,
              weight: isCurrent ? FontWeight.w700 : FontWeight.w500,
              height: 1.3,
              color: isCurrent ? semantic.ink : semantic.inkMuted,
            ),
          ),
        ),
      ],
    );
  }
}
