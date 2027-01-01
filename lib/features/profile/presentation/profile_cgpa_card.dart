import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/student_profile.dart';

/// Green contour CGPA privacy card reused on Profile and Guest Mode Home.
class ProfileCgpaCard extends StatelessWidget {
  const ProfileCgpaCard({
    required this.profile,
    required this.unlocked,
    required this.onTap,
    required this.onHide,
    super.key,
    this.cardKey = const Key('profile_cgpa_card'),
    this.demoPinHint,
  });

  final StudentProfile profile;
  final bool unlocked;
  final VoidCallback onTap;
  final VoidCallback onHide;
  final Key cardKey;
  final String? demoPinHint;

  static String _formatCredits(double value) {
    final rounded = (value * 100).round() / 100;
    if ((rounded - rounded.roundToDouble()).abs() < 0.001) {
      return rounded.round().toString();
    }
    if ((rounded * 10 - (rounded * 10).roundToDouble()).abs() < 0.001) {
      return rounded.toStringAsFixed(1);
    }
    return rounded.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final remaining = (profile.totalCredits - profile.completedCredits)
        .clamp(0.0, double.infinity);
    final progress = profile.creditCompletionRatio;
    final highlight = context.semantic.highlight;
    final onHighlight = context.semantic.onHighlight;
    const muted = AmraustPalette.onFillMutedLight;
    const ink = AmraustPalette.inkLight;
    final showPinBadge =
        !unlocked && demoPinHint != null && demoPinHint!.isNotEmpty;

    return Material(
      key: cardKey,
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AmraustRadii.card),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.9, -1.52),
            end: Alignment(0.9, 1.52),
            colors: <Color>[Color(0xFF063D2C), Color(0xFF0D783F)],
            stops: <double>[0.0, 0.926],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _CgpaContourPainter(),
                ),
              ),
            ),
            InkWell(
              onTap: onTap,
              splashColor: Colors.white.withValues(alpha: 0.10),
              highlightColor: Colors.white.withValues(alpha: 0.06),
              excludeFromSemantics: true,
              canRequestFocus: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OverflowBar(
                      spacing: 8,
                      overflowSpacing: 8,
                      alignment: MainAxisAlignment.spaceBetween,
                      overflowAlignment: OverflowBarAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'CGPA',
                                        style: AmraustText.style(
                                          size: 14,
                                          weight: FontWeight.w600,
                                          height: 17 / 14,
                                          color: muted,
                                        ),
                                      ),
                                      if (showPinBadge) ...[
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Container(
                                            key: const Key(
                                              'cgpa_card_demo_pin_badge',
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: highlight,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                AmraustRadii.pill,
                                              ),
                                            ),
                                            child: Text(
                                              'PIN: $demoPinHint',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AmraustText.style(
                                                size: 11.5,
                                                weight: FontWeight.w700,
                                                height: 1.15,
                                                color: onHighlight,
                                                tabular: true,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (unlocked)
                                    Text(
                                      profile.cgpa > 0
                                          ? profile.cgpa.toStringAsFixed(2)
                                          : '—',
                                      style: AmraustText.style(
                                        size: 39,
                                        weight: FontWeight.w700,
                                        height: 1,
                                        color: Colors.white,
                                        tabular: true,
                                      ),
                                    )
                                  else
                                    Semantics(
                                      key: const Key('profile_cgpa_hidden_dots'),
                                      label: 'CGPA hidden',
                                      excludeSemantics: true,
                                      child: SizedBox(
                                        height: 39,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (var i = 0; i < 4; i++) ...[
                                              if (i > 0) const SizedBox(width: 6),
                                              const SizedBox.square(
                                                dimension: 11,
                                                child: DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (unlocked) ...[
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: 'Hide CGPA',
                                onPressed: onHide,
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(44, 44),
                                  fixedSize: const Size(44, 44),
                                  padding: const EdgeInsets.only(top: 12),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  foregroundColor: muted,
                                  overlayColor:
                                      Colors.white.withValues(alpha: 0.12),
                                ),
                                icon: const AmraustIcon(
                                  'eye-off',
                                  size: 21,
                                  color: muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                        FilledButton(
                          onPressed: onTap,
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                unlocked ? highlight : Colors.white,
                            foregroundColor: ink,
                            overlayColor: ink.withValues(alpha: 0.08),
                            elevation: 0,
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            shape: const StadiumBorder(),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            textStyle: AmraustText.style(
                              size: 16,
                              weight: FontWeight.w700,
                              height: 21 / 16,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!unlocked) ...[
                                const AmraustIcon(
                                  'fingerprint',
                                  size: 22,
                                  color: AmraustPalette.fillLight,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  unlocked ? 'View results' : 'Unlock CGPA',
                                ),
                              ),
                              if (unlocked) ...[
                                const SizedBox(width: 6),
                                const AmraustIcon(
                                  'chevron-right',
                                  size: 18,
                                  color: ink,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Semantics(
                      label: 'Credit progress',
                      value: '${(progress * 100).round()}%',
                      child: ExcludeSemantics(
                        child: Row(
                          children: [
                            for (var i = 0; i < 8; i++) ...[
                              if (i > 0) const SizedBox(width: 4),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: SizedBox(
                                    height: 6,
                                    child: DecoratedBox(
                                      decoration: const BoxDecoration(
                                        color: Color(0x38FFFFFF),
                                      ),
                                      child: (progress * 8 - i).clamp(0.0, 1.0) >
                                              0
                                          ? FractionallySizedBox(
                                              alignment: AlignmentDirectional
                                                  .centerStart,
                                              widthFactor: (progress * 8 - i)
                                                  .clamp(0.0, 1.0),
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: highlight,
                                                  borderRadius:
                                                      BorderRadius.circular(3),
                                                ),
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          flex: 2,
                          child: Text(
                            '${_formatCredits(profile.completedCredits)} of '
                            '${_formatCredits(profile.totalCredits)} credits done',
                            style: AmraustText.style(
                              size: 14,
                              weight: FontWeight.w500,
                              height: 18 / 14,
                              color: Colors.white,
                              tabular: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${_formatCredits(remaining)} to go',
                            textAlign: TextAlign.end,
                            style: AmraustText.style(
                              size: 14,
                              weight: FontWeight.w500,
                              height: 18 / 14,
                              color: muted,
                              tabular: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CgpaContourPainter extends CustomPainter {
  const _CgpaContourPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF90F1A8).withValues(alpha: 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..isAntiAlias = true;

    for (var i = 0; i < 12; i++) {
      final w = 116.0 + 15.0 * i;
      final h = 124.0 + 10.0 * i;
      final rightInset = 8.0 - 6.0 * i;
      final left = size.width - rightInset - w;
      final top = -82.0 - 3.0 * i;
      canvas.drawOval(Rect.fromLTWH(left, top, w, h).deflate(0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CgpaContourPainter oldDelegate) => false;
}
