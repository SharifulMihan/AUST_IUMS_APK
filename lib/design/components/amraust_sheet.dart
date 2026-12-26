import 'package:material_ui/material_ui.dart';

import '../layout/responsive_layout.dart';
import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';
import 'amraust_icon.dart';

/// Shows a bottom sheet on phones (radius 30 top, 40 x 4 handle) and a centred
/// dialog on tablets (max 520 wide, radius 32, top-right close button).
Future<T?> showAmraustSheetOrDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isDismissible = true,
  String? title,
}) {
  final isTablet = context.isTablet;
  final semantic = context.semantic;
  final isDark = context.isDarkMode;

  if (isTablet) {
    return showDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Dialog(
        backgroundColor: semantic.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.dialog),
        ),
        child: ConstrainedBox(
          key: const Key('amraust_dialog_surface'),
          constraints: const BoxConstraints(maxWidth: AmraustSizes.tabletDialog),
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  32,
                  isDismissible ? 54 : 32,
                  32,
                  28,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (title != null) ...[
                      Text(
                        title,
                        style: AmraustText.sheetTitle(color: semantic.ink),
                      ),
                      const SizedBox(height: 18),
                    ],
                    builder(ctx),
                  ],
                ),
              ),
              if (isDismissible)
                Positioned(
                  right: 12,
                  top: 12,
                  child: Semantics(
                    button: true,
                    label: 'Close',
                    child: InkWell(
                      onTap: () => Navigator.of(ctx).maybePop(),
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: AmraustSizes.touchMin,
                        height: AmraustSizes.touchMin,
                        child: Center(
                          child: AmraustIcon(
                            'close',
                            size: AmraustSizes.icon,
                            color: semantic.inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: semantic.surface,
    barrierColor: semantic.scrim.withValues(alpha: isDark ? 0.72 : 0.65),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AmraustRadii.sheetTop),
      ),
    ),
    builder: (ctx) {
      final viewInsets = MediaQuery.viewInsetsOf(ctx);
      return Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AmraustSpacing.pageSide,
              0,
              AmraustSpacing.pageSide,
              24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: isDismissible
                      ? () => Navigator.of(ctx).maybePop()
                      : null,
                  child: SizedBox(
                    height: 36,
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: semantic.inkMuted,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
                if (title != null) ...[
                  Text(
                    title,
                    style: AmraustText.sheetTitle(color: semantic.ink),
                  ),
                  const SizedBox(height: 18),
                ],
                builder(ctx),
              ],
            ),
          ),
        ),
      );
    },
  );
}
