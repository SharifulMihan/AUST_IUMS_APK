import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../tokens/app_tokens.dart';

/// Smoothly expands or collapses content built lazily only while visible.
class CollapsibleSection extends StatefulWidget {
  const CollapsibleSection({
    required this.expanded,
    required this.builder,
    this.duration = AppDurations.normal,
    super.key,
  });

  final bool expanded;
  final WidgetBuilder builder;
  final Duration duration;

  @override
  State<CollapsibleSection> createState() => _CollapsibleSectionState();
}

class _CollapsibleSectionState extends State<CollapsibleSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curve;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: widget.expanded ? 1.0 : 0.0,
    );
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void didUpdateWidget(covariant CollapsibleSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration) {
      _controller.duration = widget.duration;
    }
    if (widget.expanded != oldWidget.expanded) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = widget.expanded ? 1.0 : 0.0;
      } else {
        if (widget.expanded) {
          _controller.forward();
        } else {
          _controller.reverse();
        }
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        if (_controller.isDismissed && !widget.expanded) {
          return const SizedBox.shrink();
        }
        final factor = _curve.value.clamp(0.0, 1.0);
        return IgnorePointer(
          ignoring: !widget.expanded,
          child: ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: factor,
              child: Opacity(
                opacity: factor,
                child: widget.builder(context),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Compact pill indicator communicating expandable detail state.
class DetailTogglePill extends StatelessWidget {
  const DetailTogglePill({
    required this.expanded,
    super.key,
    this.collapsedLabel = 'Show details',
    this.expandedLabel = 'Hide details',
  });

  final bool expanded;
  final String collapsedLabel;
  final String expandedLabel;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            expanded ? expandedLabel : collapsedLabel,
            style: context.textTheme.labelSmall?.copyWith(
              color: primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(width: 2),
          AnimatedRotation(
            turns: expanded ? 0.5 : 0.0,
            duration: AppDurations.normal,
            curve: Curves.easeOutCubic,
            child: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: primary,
            ),
          ),
        ],
      ),
    );
  }
}
