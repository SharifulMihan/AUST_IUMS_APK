import 'package:material_ui/material_ui.dart';

/// Typography helpers for the bundled **Anek Bangla** variable font.
///
/// Sets explicit `wght` and `wdth` [FontVariation] axes and
/// [TextLeadingDistribution.even] so English and Bangla text sit centered in
/// buttons, tiles, and chips across Android devices.
abstract final class AmraustText {
  static const String fontFamily = 'Anek Bangla';

  static TextStyle style({
    required double size,
    FontWeight weight = FontWeight.w400,
    double width = 100,
    double? height,
    Color? color,
    double? letterSpacing,
    bool tabular = false,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      fontVariations: <FontVariation>[
        FontVariation('wght', weight.value.toDouble()),
        FontVariation('wdth', width),
      ],
      height: height,
      color: color,
      letterSpacing: letterSpacing,
      leadingDistribution: TextLeadingDistribution.even,
      fontFeatures:
          tabular ? const <FontFeature>[FontFeature.tabularFigures()] : null,
    );
  }

  /// Main tab title: 30 phone, 34 tablet, w700, height 1.1.
  static TextStyle tabTitle({required bool isTablet, Color? color}) => style(
        size: isTablet ? 34 : 30,
        weight: FontWeight.w700,
        height: 1.1,
        color: color,
      );

  /// Inner page title: 22 phone, 28 tablet, w700, height 1.2.
  static TextStyle pageTitle({required bool isTablet, Color? color}) => style(
        size: isTablet ? 28 : 22,
        weight: FontWeight.w700,
        height: 1.2,
        color: color,
      );

  /// Bottom sheet or dialog title: 26, w700, height 1.15.
  static TextStyle sheetTitle({Color? color}) => style(
        size: 26,
        weight: FontWeight.w700,
        height: 1.15,
        color: color,
      );

  /// Section title: 20, w700, height 1.25.
  static TextStyle sectionTitle({Color? color}) => style(
        size: 20,
        weight: FontWeight.w700,
        height: 1.25,
        color: color,
      );

  /// Row title: 17.5, w600, height 1.25.
  static TextStyle rowTitle({Color? color}) => style(
        size: 17.5,
        weight: FontWeight.w600,
        height: 1.25,
        color: color,
      );

  /// Row second line: 14.5, w400, height 1.4.
  static TextStyle rowSubtitle({Color? color}) => style(
        size: 14.5,
        weight: FontWeight.w400,
        height: 1.4,
        color: color,
      );

  /// Body text: 16.5, w400, height 1.4.
  static TextStyle body({Color? color}) => style(
        size: 16.5,
        weight: FontWeight.w400,
        height: 1.4,
        color: color,
      );

  /// Button label: 17, w600, height 1.2.
  static TextStyle button({Color? color}) => style(
        size: 17,
        weight: FontWeight.w600,
        height: 1.2,
        color: color,
      );

  /// Chip or small button label: 15.5, w600, height 1.0.
  static TextStyle chip({Color? color}) => style(
        size: 15.5,
        weight: FontWeight.w600,
        height: 1.0,
        color: color,
      );

  /// Room number in a lead tile: 21, width 88, w700, height 1.0.
  static TextStyle roomTile({Color? color}) => style(
        size: 21,
        weight: FontWeight.w700,
        width: 88,
        height: 1.0,
        color: color,
      );

  /// Room number on the "Now" card: 40, width 88, w800, height 0.8.
  static TextStyle roomNow({Color? color}) => style(
        size: 40,
        weight: FontWeight.w800,
        width: 88,
        height: 0.8,
        color: color,
      );

  /// Countdown figure on Home: 32, width 88, w800, height 1.0.
  static TextStyle countdownHome({Color? color}) => style(
        size: 32,
        weight: FontWeight.w800,
        width: 88,
        height: 1.0,
        letterSpacing: -0.3,
        color: color,
      );

  /// Large money figure on a card: 48, width 86, w800, height 1.08.
  static TextStyle moneyHero({Color? color}) => style(
        size: 48,
        weight: FontWeight.w800,
        width: 86,
        height: 1.08,
        letterSpacing: -0.5,
        color: color,
      );

  /// Bottom bar or side rail label: 13 phone / 13.5 tablet, w500/w700, h 1.2.
  static TextStyle navLabel({
    required bool active,
    Color? color,
    bool isTablet = false,
  }) =>
      style(
        size: isTablet ? 13.5 : 13,
        weight: active ? FontWeight.w700 : FontWeight.w500,
        height: 1.2,
        color: color,
      );
}
