import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';

class BusMoreTile extends StatelessWidget {
  const BusMoreTile({required this.onTap, super.key});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.semantic;
    return AmraustCard(
      onTap: onTap,
      color: context.isDarkMode ? colors.card : const Color(0xFFD4F3E3),
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final artWidth = (constraints.maxWidth * .60).clamp(100.0, 210.0);
          return Stack(
            children: [
              Positioned(
                right: 0,
                bottom: 0,
                child: SvgPicture.asset(
                  'assets/bus/more.svg',
                  width: artWidth,
                  excludeFromSemantics: true,
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  10,
                  constraints.maxWidth < 315 ? 113 : 156,
                  10,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bus kokhon?',
                      style: AmraustText.style(
                        size: 25,
                        weight: FontWeight.w700,
                        height: 1.1,
                        color: colors.ink,
                      ),
                    ),
                    Text(
                      'Routes & reminders',
                      style: AmraustText.style(
                        size: 15,
                        color: colors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.action,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: SizedBox(
                        width: 43,
                        height: 30,
                        child: Center(
                          child: AmraustIcon(
                            'forward',
                            size: 20,
                            color: colors.canvas,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
