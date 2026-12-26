import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';
import 'amraust_icon.dart';

/// 44dp pill filter or selector chip. Selected = `fill` with white label.
class AmraustChip extends StatelessWidget {
  const AmraustChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
    this.iconName,
    this.onDarkSurface = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? iconName;
  final bool onDarkSurface;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final bg = selected
        ? semantic.fill
        : (onDarkSurface ? semantic.raisedTile : semantic.tint);
    final fg = selected ? semantic.onFill : semantic.ink;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AmraustSizes.chipHeight,
              minWidth: AmraustSizes.touchMin,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (iconName != null) ...[
                    AmraustIcon(iconName!, size: 18, color: fg),
                    const SizedBox(width: 7),
                  ],
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: AmraustText.chip(color: fg),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Option descriptor for [AmraustSegmentedSwitch] and [AmraustTwoWaySwitch].
class AmraustSwitchOption<T> {
  const AmraustSwitchOption({
    required this.value,
    required this.label,
    this.iconName,
  });

  final T value;
  final String label;
  final String? iconName;
}

/// Pill track segmented control with 2 or 3 options (e.g. Auto / Light / Dark,
/// Day / Week, Section / Only me).
class AmraustSegmentedSwitch<T> extends StatelessWidget {
  const AmraustSegmentedSwitch({
    required this.options,
    required this.value,
    required this.onChanged,
    super.key,
    this.height = AmraustSizes.chipHeight,
    this.onDarkSurface = false,
  });

  final List<AmraustSwitchOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;
  final bool onDarkSurface;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final trackColor = onDarkSurface ? semantic.raisedTile : semantic.tint;
    final radius = BorderRadius.circular(height / 2);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Container(
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: radius,
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: _SegmentItem(
                label: option.label,
                iconName: option.iconName,
                selected: option.value == value,
                height: height,
                disableAnimations: disableAnimations,
                onTap: () => onChanged(option.value),
              ),
            ),
        ],
      ),
    );
  }
}

class _SegmentItem extends StatelessWidget {
  const _SegmentItem({
    required this.label,
    required this.selected,
    required this.height,
    required this.disableAnimations,
    required this.onTap,
    this.iconName,
  });

  final String label;
  final String? iconName;
  final bool selected;
  final double height;
  final bool disableAnimations;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final fg = selected ? semantic.onFill : semantic.ink;
    final radius = BorderRadius.circular(height / 2);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            constraints: BoxConstraints(minHeight: height),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? semantic.fill : Colors.transparent,
              borderRadius: radius,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (iconName != null) ...[
                  AmraustIcon(iconName!, size: 19, color: fg),
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AmraustText.chip(color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Convenience two-way pill switch matching DESIGN.md (e.g. Day / Week,
/// Section / Only me, Poster / Announcement).
class AmraustTwoWaySwitch extends StatelessWidget {
  const AmraustTwoWaySwitch({
    required this.firstLabel,
    required this.secondLabel,
    required this.selectedIndex,
    required this.onChanged,
    super.key,
    this.firstIconName,
    this.secondIconName,
    this.height = 50,
    this.onDarkSurface = false,
  });

  final String firstLabel;
  final String secondLabel;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final String? firstIconName;
  final String? secondIconName;
  final double height;
  final bool onDarkSurface;

  @override
  Widget build(BuildContext context) {
    return AmraustSegmentedSwitch<int>(
      height: height,
      onDarkSurface: onDarkSurface,
      value: selectedIndex,
      onChanged: onChanged,
      options: <AmraustSwitchOption<int>>[
        AmraustSwitchOption<int>(
          value: 0,
          label: firstLabel,
          iconName: firstIconName,
        ),
        AmraustSwitchOption<int>(
          value: 1,
          label: secondLabel,
          iconName: secondIconName,
        ),
      ],
    );
  }
}
