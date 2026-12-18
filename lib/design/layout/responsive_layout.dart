import 'package:material_ui/material_ui.dart';

/// Responsive window-size classification for Phone, Foldable, and Tablet displays.
enum ScreenSizeClass { compact, medium, expanded }

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  ScreenSizeClass get screenSizeClass {
    final w = screenWidth;
    if (w >= 900) return ScreenSizeClass.expanded;
    if (w >= 600) return ScreenSizeClass.medium;
    return ScreenSizeClass.compact;
  }

  bool get isTablet => screenWidth >= 600;
  bool get isLargeTablet => screenWidth >= 900;
}

/// Constrains page content cleanly on tablets & landscape screens while keeping
/// full-bleed comfort on phones.
class AdaptiveContent extends StatelessWidget {
  const AdaptiveContent({
    required this.child,
    super.key,
    this.maxWidth = 860,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (!context.isTablet) return child;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Renders children in a crisp 2-column grid on tablets (`>= 680dp`) and a
/// clean vertical stack on phones.
class AdaptiveTwoColumnList extends StatelessWidget {
  const AdaptiveTwoColumnList({
    required this.children,
    super.key,
    this.spacing = 12,
    this.tabletBreakpoint = 680,
  });

  final List<Widget> children;
  final double spacing;
  final double tabletBreakpoint;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < tabletBreakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1) SizedBox(height: spacing),
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += 2) {
          final hasSecond = i + 1 < children.length;
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: children[i]),
                  SizedBox(width: spacing),
                  Expanded(
                    child: hasSecond
                        ? children[i + 1]
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          );
          if (i + 2 < children.length) {
            rows.add(SizedBox(height: spacing));
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}
