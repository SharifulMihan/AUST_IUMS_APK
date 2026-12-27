import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/result_models.dart';
import '../../shared/domain/models/routine_models.dart';

/// Interactive CGPA calculator screen (`12-calculator`).
///
/// Simulations are independent of official results and saved credit totals.
class CgpaCalculatorScreen extends StatefulWidget {
  const CgpaCalculatorScreen({
    required this.results,
    this.routine = const [],
    super.key,
  });

  final AcademicResults results;
  final List<RoutineClass> routine;

  @override
  State<CgpaCalculatorScreen> createState() => _CgpaCalculatorScreenState();
}

class _CgpaCalculatorScreenState extends State<CgpaCalculatorScreen> {
  static const List<double> _standardCredits = <double>[
    0.75,
    1.0,
    1.5,
    2.0,
    3.0,
    4.0,
  ];
  static final List<String> _gradeOrder =
      CgpaCalculator.austScale.keys.toList(growable: false);

  SemesterResult? _sourceSemester;
  late List<_EditableCourse> _initialCourses;
  late List<_EditableCourse> _courses;

  @override
  void initState() {
    super.initState();
    _load(_past.firstOrNull);
  }

  Iterable<SemesterResult> get _past => widget.results.semesters.where(
    (sem) => sem.courses.any((c) => c.hasPublishedGrade),
  );

  void _load(SemesterResult? semester) {
    _sourceSemester = semester;
    final seen = <String>{};
    if (semester == null) {
      _initialCourses = [
        for (final slot in widget.routine)
          if (seen.add(slot.courseCode.trim().toUpperCase()))
            _EditableCourse(
              code: slot.courseCode,
              name: slot.courseTitle,
              credits: slot.isLab ? 1.5 : 3,
              grade: 'A',
              originalGrade: null,
            ),
      ];
    } else {
      _initialCourses = [
        for (final c in semester.courses.where((c) => c.hasPublishedGrade))
          _EditableCourse(
            code: c.courseCode,
            name: c.courseTitle,
            credits: c.credits,
            grade: c.gradeLetter.trim().toUpperCase(),
            originalGrade: c.gradeLetter.trim().toUpperCase(),
          ),
      ];
    }
    _courses = _initialCourses.map((c) => c.copy()).toList();
  }

  @override
  void didUpdateWidget(CgpaCalculatorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_sourceSemester == null &&
        _courses.isEmpty &&
        !_isModified &&
        oldWidget.routine.isEmpty &&
        widget.routine.isNotEmpty) {
      _load(null);
    }
  }

  Future<void> _goal() async {
    final results = widget.results;
    var target = '';
    var remaining = (results.totalCredits - results.completedCredits)
        .clamp(0, double.infinity)
        .toString();
    var cap = 'A+';
    await showDialog<void>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (ctx, rebuild) {
          String answer;
          try {
            final goal = CgpaCalculator.solveGoal(
              currentCgpa: results.cgpa,
              completedCredits: results.completedCredits,
              target: double.parse(target),
              remaining: double.parse(remaining),
              ceiling: CgpaCalculator.austScale[cap]!,
            );
            final average = goal.average;
            if (average == null) {
              answer =
                  'Target unreachable. Maximum CGPA is ${goal.maximum.toStringAsFixed(3)}.';
            } else if (average == 0 && double.parse(remaining) > 0) {
            answer = 'No additional grade points are needed for this target. Course pass requirements still apply.';
          } else if (double.parse(remaining) == 0) {
              answer = 'Target already met. No credits remain.';
            } else {
              final rounded = ((average * 1000 - 1e-8).ceil() / 1000)
                  .toStringAsFixed(3);
              answer =
                  'Required average ≥ $rounded. A grade of ${goal.uniformGrade} in every course is sufficient for this CGPA.';
            }
          } on FormatException {
            answer = 'Enter a target from 0 to 4 and valid remaining credits.';
          }
          return AlertDialog(
            title: const Text('Target CGPA'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Based on your recorded CGPA of ${results.cgpa.toStringAsFixed(2)}',
                ),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Target CGPA'),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (v) => rebuild(() => target = v),
                ),
                TextFormField(
                  initialValue: remaining,
                  decoration: const InputDecoration(
                    labelText: 'Remaining credits',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (v) => rebuild(() => remaining = v),
                ),
                DropdownButtonFormField<String>(
                  initialValue: cap,
                  decoration: const InputDecoration(
                    labelText: 'Highest planned grade',
                  ),
                  items: [
                    for (final grade in _gradeOrder)
                      DropdownMenuItem(value: grade, child: Text(grade)),
                  ],
                  onChanged: (v) => rebuild(() => cap = v!),
                ),
                Text(answer),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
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

  void _stepGrade(int index, int delta) {
    final current = _courses[index].grade;
    final pos = _gradeOrder.indexOf(current);
    if (pos == -1) return;
    // _gradeOrder is highest ('A+') at 0 to lowest ('F') at end.
    final nextPos = pos - delta;
    if (nextPos < 0 || nextPos >= _gradeOrder.length) return;
    setState(() => _courses[index].grade = _gradeOrder[nextPos]);
  }

  Future<void> _pickGrade(BuildContext context, int index) async {
    final course = _courses[index];
    final chosen = await showAmraustSheetOrDialog<String>(
      context: context,
      title: course.code.isNotEmpty ? course.code : course.name,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in CgpaCalculator.austScale.entries)
            AmraustRow(
              title: '${entry.key} (${entry.value.toStringAsFixed(2)})',
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              borderRadius: BorderRadius.circular(AmraustRadii.tile),
              trailing: entry.key == course.grade
                  ? AmraustIcon('check', size: 20, color: ctx.semantic.action)
                  : null,
              onTap: () => Navigator.of(ctx).pop(entry.key),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() => _courses[index].grade = chosen);
  }

  Future<void> _editCourseCreditsOrRemove(BuildContext context, int index) async {
    final course = _courses[index];
    final opts = <double>[..._standardCredits];
    if (!opts.any((v) => (v - course.credits).abs() < 0.001)) {
      opts.add(course.credits);
      opts.sort();
    }

    await showAmraustSheetOrDialog<void>(
      context: context,
      title: course.code.isNotEmpty ? '${course.code} credits' : 'Course credits',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            initialValue: course.name,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Course name'),
            onChanged: (v) {
              if (v.trim().isNotEmpty) setState(() => course.name = v.trim());
            },
          ),
          for (final cr in opts)
            AmraustRow(
              title: '${_formatCreditNumber(cr)} credits',
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              borderRadius: BorderRadius.circular(AmraustRadii.tile),
              trailing: (cr - course.credits).abs() < 0.001
                  ? AmraustIcon('check', size: 20, color: ctx.semantic.action)
                  : null,
              onTap: () {
                setState(() => _courses[index].credits = cr);
                Navigator.of(ctx).pop();
              },
            ),
          if (_courses.length > 1 || _sourceSemester == null) ...[
            const SizedBox(height: 16),
            AmraustButton(
              label: 'Remove course',
              iconName: 'trash',
              variant: AmraustButtonVariant.danger,
              onPressed: () {
                setState(() => _courses.removeAt(index));
                Navigator.of(ctx).pop();
              },
            ),
          ],
        ],
      ),
    );
  }

  static String _formatCreditNumber(double cr) {
    if ((cr * 100).round() % 10 != 0) return cr.toStringAsFixed(2);
    if ((cr * 10).round() % 10 != 0) return cr.toStringAsFixed(1);
    return cr.toStringAsFixed(0);
  }

  static String _dottedShortLabel(String raw) {
    return raw.trim().replaceAll('-', '.');
  }

  @override
  Widget build(BuildContext context) {
    final originalPlanned = _initialCourses
        .map(
          (e) => PlannedCourse(
            title: e.name,
            credits: e.credits,
            targetGradePoint: CgpaCalculator.gradePointForLetter(e.grade),
          ),
        )
        .toList(growable: false);
    final editedPlanned = _courses
        .map(
          (e) => PlannedCourse(
            title: e.name,
            credits: e.credits,
            targetGradePoint: CgpaCalculator.gradePointForLetter(e.grade),
          ),
        )
        .toList(growable: false);

    final projected = _sourceSemester != null && !_isModified
        ? widget.results.cgpa
        : _sourceSemester != null
        ? CgpaCalculator.recalculateCgpaReplacingSemester(
            currentCgpa: widget.results.cgpa,
            completedCredits: widget.results.completedCredits,
            originalSemesterCourses: originalPlanned,
            editedSemesterCourses: editedPlanned,
          )
        : CgpaCalculator.projectCgpa(
            currentCgpa: widget.results.cgpa,
            completedCredits: widget.results.completedCredits,
            plannedCourses: editedPlanned,
          );
    final originalSemGpa = CgpaCalculator.semesterGpa(originalPlanned);
    final semGpa = CgpaCalculator.semesterGpa(editedPlanned);
    final diff = projected - widget.results.cgpa;

    final semantic = context.semantic;
    final isTablet = context.isTablet;
    final isLargeTablet = context.isLargeTablet;

    final String deltaLabel;
    if (diff > 0.004) {
      deltaLabel =
          'Up ${diff.toStringAsFixed(2)} from ${widget.results.cgpa.toStringAsFixed(2)}';
    } else if (diff < -0.004) {
      deltaLabel =
          'Down ${diff.abs().toStringAsFixed(2)} from ${widget.results.cgpa.toStringAsFixed(2)}';
    } else {
      deltaLabel = 'Same as ${widget.results.cgpa.toStringAsFixed(2)}';
    }

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 14 : 8,
        AmraustSpacing.pageSide,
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
                    child: AmraustIcon('back', size: 24, color: semantic.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'CGPA calculator',
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
          AmraustButton(
            label: 'Reset',
            variant: AmraustButtonVariant.text,
            expanded: false,
            onPressed: _isModified ? _resetCourses : null,
          ),
        ],
      ),
    );

    final heroCard = AmraustCard(
      color: semantic.fill,
      radius: AmraustRadii.hero,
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
                  'Your CGPA would be',
                  style: AmraustText.style(
                    size: 16,
                    weight: FontWeight.w500,
                    height: 1.3,
                    color: semantic.onFillMuted,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    projected.toStringAsFixed(2),
                    style: AmraustText.style(
                      size: 72,
                      weight: FontWeight.w800,
                      width: 84,
                      height: 0.95,
                      letterSpacing: -2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: AmraustHighlighterLabel(
                    label: deltaLabel,
                    style: AmraustText.style(
                      size: 15.5,
                      weight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _isModified && _sourceSemester != null
                      ? 'Semester GPA ${semGpa.toStringAsFixed(2)} (was ${originalSemGpa.toStringAsFixed(2)})'
                      : 'Semester GPA ${semGpa.toStringAsFixed(2)}',
                  textAlign: TextAlign.end,
                  style: AmraustText.style(
                    size: 15,
                    weight: FontWeight.w500,
                    height: 1.3,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final addButton = Padding(
      padding: const EdgeInsets.fromLTRB(
        AmraustSpacing.pageSide,
        12,
        AmraustSpacing.pageSide,
        0,
      ),
      child: AmraustButton(
        label: 'Add a course',
        iconName: 'plus',
        variant: AmraustButtonVariant.secondary,
        onPressed: () {
          setState(() {
            _courses.add(
              _EditableCourse(
                code: '',
                name: 'Course ${_courses.length + 1}',
                credits: 3.0,
                grade: 'A',
                originalGrade: null,
              ),
            );
          });
        },
      ),
    );

    final sectionHeader = Padding(
      padding: const EdgeInsets.fromLTRB(
        AmraustSpacing.pageSide,
        AmraustSpacing.sectionTop,
        AmraustSpacing.pageSide,
        AmraustSpacing.sectionBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  _sourceSemester != null
                      ? 'Semester ${_dottedShortLabel(_sourceSemester!.shortLabel)}'
                      : 'Courses',
                  style: AmraustText.sectionTitle(color: semantic.ink),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${_courses.length} ${_courses.length == 1 ? 'course' : 'courses'}',
                style: AmraustText.style(
                  size: 15,
                  weight: FontWeight.w400,
                  height: 1.3,
                  color: semantic.inkMuted,
                ),
              ),
            ],
          ),
          if (_sourceSemester != null) ...[
            const SizedBox(height: 3),
            Text(
              'Only published grades are included. Changes are estimates.',
              style: AmraustText.rowSubtitle(color: semantic.inkMuted),
            ),
          ],
        ],
      ),
    );

    final coursesColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceAround,
          children: [
            PopupMenuButton<int>(
              onSelected: (i) =>
                  setState(() => _load(i < 0 ? null : _past.elementAt(i))),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: -1,
                  child: Text('Project current semester'),
                ),
                for (final e in _past.indexed)
                  PopupMenuItem(
                    value: e.$1,
                    child: Text(
                      'Edit ${e.$2.semesterName} (${e.$2.shortLabel})',
                    ),
                  ),
              ],
              child: Chip(
                label: Text(
                  _sourceSemester == null
                      ? 'Project current semester ▾'
                      : 'Edit past semester ▾',
                ),
              ),
            ),
            TextButton(onPressed: _goal, child: const Text('Target CGPA')),
          ],
        ),
        if (_sourceSemester == null)
          const Text(
            'Check estimated credits and grades before using the projection.',
          ),
        sectionHeader,
        for (var i = 0; i < _courses.length; i++)
          _CalculatorCourseRow(
            course: _courses[i],
            gradeOrder: _gradeOrder,
            onTapGrade: () => _pickGrade(context, i),
            onTapCredits: () => _editCourseCreditsOrRemove(context, i),
            onLower: () => _stepGrade(i, -1),
            onRaise: () => _stepGrade(i, 1),
          ),
      ],
    );

    if (isLargeTablet) {
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heroCard,
                          addButton,
                        ],
                      ),
                    ),
                    Expanded(flex: 6, child: coursesColumn),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final singleCol = SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: 6),
          heroCard,
          coursesColumn,
          addButton,
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: isTablet
            ? Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: singleCol,
                ),
              )
            : singleCol,
      ),
    );
  }
}

class _CalculatorCourseRow extends StatelessWidget {
  const _CalculatorCourseRow({
    required this.course,
    required this.gradeOrder,
    required this.onTapGrade,
    required this.onTapCredits,
    required this.onLower,
    required this.onRaise,
  });

  final _EditableCourse course;
  final List<String> gradeOrder;
  final VoidCallback onTapGrade;
  final VoidCallback onTapCredits;
  final VoidCallback onLower;
  final VoidCallback onRaise;

  String _formatCredits(double cr) {
    if ((cr * 100).round() % 10 != 0) return cr.toStringAsFixed(2);
    if ((cr * 10).round() % 10 != 0) return cr.toStringAsFixed(1);
    return cr.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final pos = gradeOrder.indexOf(course.grade);
    final canRaise = pos > 0;
    final canLower = pos >= 0 && pos < gradeOrder.length - 1;
    final gp = CgpaCalculator.gradePointForLetter(course.grade);
    final isEdited =
        course.originalGrade != null && course.grade != course.originalGrade;
    final courseLabel =
        course.code.trim().isNotEmpty ? course.code.trim() : course.name;
    final metaLine = course.code.trim().isNotEmpty
        ? '${course.code.trim()} · ${_formatCredits(course.credits)} credits'
        : '${_formatCredits(course.credits)} credits';

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AmraustSpacing.pageSide,
        vertical: 8,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Semantics(
            button: true,
            label:
                'Change grade for $courseLabel, currently ${course.grade} (${gp.toStringAsFixed(2)})',
            child: InkWell(
              onTap: onTapGrade,
              borderRadius: BorderRadius.circular(AmraustRadii.tile),
              child: AmraustLeadTile(
                primaryText: course.grade,
                secondaryText: gp.toStringAsFixed(2),
                backgroundColor: isEdited ? semantic.fill : null,
                foregroundColor: isEdited ? Colors.white : null,
              ),
            ),
          ),
          const SizedBox(width: AmraustSpacing.rowGap),
          Expanded(
            child: InkWell(
              onTap: onTapCredits,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      course.name,
                      style: AmraustText.style(
                        size: 16,
                        weight: FontWeight.w600,
                        height: 1.25,
                        color: semantic.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: metaLine,
                            style: AmraustText.rowSubtitle(
                              color: semantic.inkMuted,
                            ),
                          ),
                          if (isEdited)
                            TextSpan(
                              text: ' · Was ${course.originalGrade}',
                              style: AmraustText.style(
                                size: 13.5,
                                weight: FontWeight.w700,
                                height: 1.3,
                                color: semantic.action,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _GradeStepButton(
            iconName: 'minus',
            semanticLabel: 'Lower grade for $courseLabel',
            enabled: canLower,
            onTap: onLower,
          ),
          const SizedBox(width: 6),
          _GradeStepButton(
            iconName: 'plus',
            semanticLabel: 'Raise grade for $courseLabel',
            enabled: canRaise,
            onTap: onRaise,
          ),
        ],
      ),
    );
  }
}

class _GradeStepButton extends StatelessWidget {
  const _GradeStepButton({
    required this.iconName,
    required this.semanticLabel,
    required this.enabled,
    required this.onTap,
  });

  final String iconName;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: Material(
        color: semantic.tint,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: AmraustSizes.touchMin,
            height: AmraustSizes.touchMin,
            child: Center(
              child: AmraustIcon(
                iconName,
                size: 20,
                color: enabled ? semantic.action : semantic.inkMuted,
              ),
            ),
          ),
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
    required this.originalGrade,
  });

  final String code;
  String name;
  final String? originalGrade;
  double credits;
  String grade;

  _EditableCourse copy() => _EditableCourse(
        code: code,
        name: name,
        credits: credits,
        grade: grade,
        originalGrade: originalGrade,
      );
}
