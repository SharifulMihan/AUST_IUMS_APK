import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/result_models.dart';

/// Detail view for a single semester's grades (`11-semester`).
class SemesterDetailScreen extends StatelessWidget {
  const SemesterDetailScreen({
    required this.semester,
    super.key,
  });

  final SemesterResult semester;

  static String _dottedShortLabel(String raw) {
    return raw.trim().replaceAll('-', '.');
  }

  static String _formatCredits(double cr) {
    if ((cr * 100).round() % 10 != 0) return cr.toStringAsFixed(2);
    if ((cr * 10).round() % 10 != 0) return cr.toStringAsFixed(1);
    return cr.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isTablet = context.isTablet;
    final isLargeTablet = context.isLargeTablet;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 14 : 8,
        AmraustSpacing.pageSide,
        12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  semester.semesterName,
                  style: AmraustText.pageTitle(
                    isTablet: isLargeTablet,
                    color: semantic.ink,
                  ),
                ),
                Text(
                  'Semester ${_dottedShortLabel(semester.shortLabel)}',
                  style: AmraustText.style(
                    size: 14.5,
                    weight: FontWeight.w400,
                    height: 1.3,
                    color: semantic.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final summaryCard = AmraustCard(
      color: isDark ? semantic.card : semantic.tint,
      radius: AmraustRadii.hero,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          Expanded(
            child: _SummaryStat(
              label: 'GPA',
              value: semester.gpa.toStringAsFixed(2),
              valueColor: semantic.action,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SummaryStat(
              label: 'CGPA after',
              value: semester.cumulativeCgpa.toStringAsFixed(2),
              valueColor: semantic.ink,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SummaryStat(
              label: 'Credits',
              value: _formatCredits(semester.credits),
              valueColor: semantic.ink,
            ),
          ),
        ],
      ),
    );

    final gradesSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AmraustSpacing.pageSide,
            AmraustSpacing.sectionTop,
            AmraustSpacing.pageSide,
            AmraustSpacing.sectionBottom,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Grades',
                  style: AmraustText.sectionTitle(color: semantic.ink),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${semester.courses.length} ${semester.courses.length == 1 ? 'course' : 'courses'}',
                  textAlign: TextAlign.end,
                  style: AmraustText.style(
                    size: 15,
                    weight: FontWeight.w400,
                    height: 1.3,
                    color: semantic.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final course in semester.courses)
          () {
            final grade = course.gradeLetter.trim().toUpperCase();
            final hasGrade = CgpaCalculator.isPublishedGrade(grade);
            final gp = course.effectiveGradePoint;
            final isFail = grade == 'F';
            return AmraustRow(
              title: course.courseTitle,
              subtitle:
                  '${course.courseCode} · ${_formatCredits(course.credits)} credits',
              leading: AmraustLeadTile(
                primaryText: grade.isEmpty ? '—' : grade,
                backgroundColor: isFail ? semantic.dangerTint : null,
                foregroundColor: isFail ? semantic.danger : null,
              ),
              trailing: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    hasGrade ? gp.toStringAsFixed(2) : '—',
                    style: AmraustText.style(
                      size: 18.5,
                      weight: FontWeight.w800,
                      width: 88,
                      height: 1.15,
                      color: isFail
                          ? semantic.danger
                          : (hasGrade ? semantic.action : semantic.inkMuted),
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
            );
          }(),
      ],
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: isLargeTablet
            ? SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: summaryCard),
                        Expanded(flex: 6, child: gradesSection),
                      ],
                    ),
                  ],
                ),
              )
            : (isTablet
                ? Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            header,
                            summaryCard,
                            gradesSection,
                          ],
                        ),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        summaryCard,
                        gradesSection,
                      ],
                    ),
                  )),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AmraustText.style(
            size: 14.5,
            weight: FontWeight.w500,
            height: 1.3,
            color: semantic.inkMuted,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AmraustText.style(
              size: 34,
              weight: FontWeight.w800,
              width: 86,
              height: 1.05,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}
