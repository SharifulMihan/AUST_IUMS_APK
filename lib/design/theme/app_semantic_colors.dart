import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';

/// Semantic colors for Amraust surfaces, typography, and status states.
///
/// Includes legacy status fields (`success`, `warning`, `info`, `cardBorder`,
/// `subtleSurface`) so un-migrated screens keep compiling cleanly until each
/// phase restyles them.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.canvas,
    required this.surface,
    required this.card,
    required this.tint,
    required this.raisedTile,
    required this.ink,
    required this.inkMuted,
    required this.fill,
    required this.onFill,
    required this.onFillMuted,
    required this.action,
    required this.highlight,
    required this.onHighlight,
    required this.dangerTint,
    required this.lab,
    required this.labTile,
    required this.labAccent,
    required this.labBorder,
    required this.progressTrack,
    required this.scrim,
    required this.hairline,
    required this.success,
    required this.successContainer,
    required this.warning,
    required this.warningContainer,
    required this.danger,
    required this.dangerContainer,
    required this.info,
    required this.infoContainer,
    required this.cardBorder,
    required this.subtleSurface,
  });

  // Amraust core tokens
  final Color canvas;
  final Color surface;
  final Color card;
  final Color tint;
  final Color raisedTile;
  final Color ink;
  final Color inkMuted;
  final Color fill;
  final Color onFill;
  final Color onFillMuted;
  final Color action;
  final Color highlight;
  final Color onHighlight;
  final Color dangerTint;
  final Color lab;
  final Color labTile;
  final Color labAccent;
  final Color labBorder;
  final Color progressTrack;
  final Color scrim;
  final Color hairline;

  // Legacy status tokens (aligned with Amraust palette)
  final Color success;
  final Color successContainer;
  final Color warning;
  final Color warningContainer;
  final Color danger;
  final Color dangerContainer;
  final Color info;
  final Color infoContainer;
  final Color cardBorder;
  final Color subtleSurface;

  static const AppSemanticColors light = AppSemanticColors(
    canvas: AmraustPalette.canvasLight,
    surface: AmraustPalette.surfaceLight,
    card: AmraustPalette.cardLight,
    tint: AmraustPalette.tintLight,
    raisedTile: AmraustPalette.tintLight,
    ink: AmraustPalette.inkLight,
    inkMuted: AmraustPalette.inkMutedLight,
    fill: AmraustPalette.widgetFillLight,
    onFill: Colors.white,
    onFillMuted: AmraustPalette.onFillMutedLight,
    action: AmraustPalette.actionLight,
    highlight: AmraustPalette.highlightLight,
    onHighlight: AmraustPalette.onHighlight,
    dangerTint: AmraustPalette.dangerTintLight,
    lab: AmraustPalette.labLight,
    labTile: AmraustPalette.labTileLight,
    labAccent: AmraustPalette.labAccentLight,
    labBorder: AmraustPalette.labBorderLight,
    progressTrack: AmraustPalette.progressTrackLight,
    scrim: AmraustPalette.scrimLight,
    hairline: AmraustPalette.hairlineLight,
    success: AmraustPalette.actionLight,
    successContainer: AmraustPalette.tintLight,
    warning: Color(0xFFB45309),
    warningContainer: Color(0xFFFEF3C7),
    danger: AmraustPalette.dangerLight,
    dangerContainer: AmraustPalette.dangerTintLight,
    info: Color(0xFF0369A1),
    infoContainer: Color(0xFFE0F2FE),
    cardBorder: AmraustPalette.hairlineLight,
    subtleSurface: AmraustPalette.tintLight,
  );

  static const AppSemanticColors dark = AppSemanticColors(
    canvas: AmraustPalette.canvasDark,
    surface: AmraustPalette.surfaceDark,
    card: AmraustPalette.cardDark,
    tint: AmraustPalette.tintDark,
    raisedTile: AmraustPalette.raisedTileDark,
    ink: AmraustPalette.inkDark,
    inkMuted: AmraustPalette.inkMutedDark,
    fill: AmraustPalette.widgetFillDark,
    onFill: Colors.white,
    onFillMuted: AmraustPalette.onFillMutedDark,
    action: AmraustPalette.actionDark,
    highlight: AmraustPalette.highlightDark,
    onHighlight: AmraustPalette.onHighlight,
    dangerTint: AmraustPalette.dangerTintDark,
    lab: AmraustPalette.labDark,
    labTile: AmraustPalette.labTileDark,
    labAccent: AmraustPalette.labAccentDark,
    labBorder: AmraustPalette.labBorderDark,
    progressTrack: AmraustPalette.progressTrackDark,
    scrim: AmraustPalette.scrimDark,
    hairline: AmraustPalette.hairlineDark,
    success: AmraustPalette.actionDark,
    successContainer: AmraustPalette.tintDark,
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF332308),
    danger: AmraustPalette.dangerDark,
    dangerContainer: AmraustPalette.dangerTintDark,
    info: Color(0xFF38BDF8),
    infoContainer: Color(0xFF0D283D),
    cardBorder: AmraustPalette.hairlineDark,
    subtleSurface: AmraustPalette.tintDark,
  );

  @override
  AppSemanticColors copyWith({
    Color? canvas,
    Color? surface,
    Color? card,
    Color? tint,
    Color? raisedTile,
    Color? ink,
    Color? inkMuted,
    Color? fill,
    Color? onFill,
    Color? onFillMuted,
    Color? action,
    Color? highlight,
    Color? onHighlight,
    Color? dangerTint,
    Color? lab,
    Color? labTile,
    Color? labAccent,
    Color? labBorder,
    Color? progressTrack,
    Color? scrim,
    Color? hairline,
    Color? success,
    Color? successContainer,
    Color? warning,
    Color? warningContainer,
    Color? danger,
    Color? dangerContainer,
    Color? info,
    Color? infoContainer,
    Color? cardBorder,
    Color? subtleSurface,
  }) {
    return AppSemanticColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      tint: tint ?? this.tint,
      raisedTile: raisedTile ?? this.raisedTile,
      ink: ink ?? this.ink,
      inkMuted: inkMuted ?? this.inkMuted,
      fill: fill ?? this.fill,
      onFill: onFill ?? this.onFill,
      onFillMuted: onFillMuted ?? this.onFillMuted,
      action: action ?? this.action,
      highlight: highlight ?? this.highlight,
      onHighlight: onHighlight ?? this.onHighlight,
      dangerTint: dangerTint ?? this.dangerTint,
      lab: lab ?? this.lab,
      labTile: labTile ?? this.labTile,
      labAccent: labAccent ?? this.labAccent,
      labBorder: labBorder ?? this.labBorder,
      progressTrack: progressTrack ?? this.progressTrack,
      scrim: scrim ?? this.scrim,
      hairline: hairline ?? this.hairline,
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      danger: danger ?? this.danger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      cardBorder: cardBorder ?? this.cardBorder,
      subtleSurface: subtleSurface ?? this.subtleSurface,
    );
  }

  @override
  AppSemanticColors lerp(
    covariant ThemeExtension<AppSemanticColors>? other,
    double t,
  ) {
    if (other is! AppSemanticColors) {
      return this;
    }
    return AppSemanticColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      card: Color.lerp(card, other.card, t)!,
      tint: Color.lerp(tint, other.tint, t)!,
      raisedTile: Color.lerp(raisedTile, other.raisedTile, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      fill: Color.lerp(fill, other.fill, t)!,
      onFill: Color.lerp(onFill, other.onFill, t)!,
      onFillMuted: Color.lerp(onFillMuted, other.onFillMuted, t)!,
      action: Color.lerp(action, other.action, t)!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
      onHighlight: Color.lerp(onHighlight, other.onHighlight, t)!,
      dangerTint: Color.lerp(dangerTint, other.dangerTint, t)!,
      lab: Color.lerp(lab, other.lab, t)!,
      labTile: Color.lerp(labTile, other.labTile, t)!,
      labAccent: Color.lerp(labAccent, other.labAccent, t)!,
      labBorder: Color.lerp(labBorder, other.labBorder, t)!,
      progressTrack: Color.lerp(progressTrack, other.progressTrack, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      success: Color.lerp(success, other.success, t)!,
      successContainer: Color.lerp(
        successContainer,
        other.successContainer,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerContainer: Color.lerp(dangerContainer, other.dangerContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
    );
  }
}

extension BuildContextSemanticColors on BuildContext {
  AppSemanticColors get semantic =>
      Theme.of(this).extension<AppSemanticColors>() ?? AppSemanticColors.light;

  ColorScheme get colors => Theme.of(this).colorScheme;

  TextTheme get textTheme => Theme.of(this).textTheme;

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}
