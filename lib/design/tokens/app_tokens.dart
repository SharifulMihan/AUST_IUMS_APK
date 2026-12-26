import 'package:material_ui/material_ui.dart';

/// Exact Amraust colours, taken from the approved design tokens.
abstract final class AmraustPalette {
  /// Page background.
  static const Color canvasLight = Color(0xFFFBFEFC);
  static const Color canvasDark = Color(0xFF000000);

  /// Bottom sheets, dialogs, text fields, tablet side rail.
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceDark = Color(0xFF161616);

  /// Quiet cards.
  static const Color cardLight = Color(0xFFEDF7F1);
  static const Color cardDark = Color(0xFF161616);

  /// Lead tiles, unselected chips, secondary buttons.
  static const Color tintLight = Color(0xFFDBF1E2);
  static const Color tintDark = Color(0xFF1C1C1C);

  /// Main text.
  static const Color inkLight = Color(0xFF10201A);
  static const Color inkDark = Color(0xFFF7F7F7);

  /// Second-line text, inactive icons.
  static const Color inkMutedLight = Color(0xFF50635A);
  static const Color inkMutedDark = Color(0xFFA6A6A6);

  /// Main buttons, "now" card, selected chip, switch on. Text on it is white.
  static const Color fillLight = Color(0xFF0F7039);
  static const Color fillDark = Color(0xFF127A41);
  static const Color widgetFillLight = Color(0xFF0C5A2E);
  static const Color widgetFillDark = Color(0xFF0E6234);

  /// Green text links and green icons.
  static const Color actionLight = Color(0xFF0E6B37);
  static const Color actionDark = Color(0xFF5FE08F);

  /// Second-line text on the green fill.
  static const Color onFillMutedLight = Color(0xFFD3F2DD);
  static const Color onFillMutedDark = Color(0xFFD3F2DD);

  /// Yellow: now, or needs you. Text on it is always #10201A.
  static const Color highlightLight = Color(0xFFFFE645);
  static const Color highlightDark = Color(0xFFFFE645);

  /// Money due, removing things.
  static const Color dangerLight = Color(0xFFB91F2B);
  static const Color dangerDark = Color(0xFFFF8F95);

  /// Background behind danger text.
  static const Color dangerTintLight = Color(0xFFFCE9EA);
  static const Color dangerTintDark = Color(0xFF331417);

  /// Progress track in light mode (soft green).
  static const Color progressTrackLight = Color(0xFFB0DDBF);

  /// Lab blocks/banners (calm matte slate-blue distinguishing labs from theory).
  static const Color labLight = Color(0xFFEAF0F7);
  static const Color labDark = Color(0xFF141B24);
  static const Color labTileLight = Color(0xFFDCE6F2);
  static const Color labTileDark = Color(0xFF1E2937);
  static const Color labAccentLight = Color(0xFF2B4C7E);
  static const Color labAccentDark = Color(0xFF9FBCE0);
  static const Color labBorderLight = Colors.transparent;
  static const Color labBorderDark = Colors.transparent;

  /// Phone page behind a sheet.
  static const Color scrimLight = Color(0xFF7E8C84);
  static const Color scrimDark = Color(0xFF000000);

  /// Hairline above the bottom bar.
  static const Color hairlineLight = Color(0xFFD8E9DE);
  static const Color hairlineDark = Color(0xFF1F1F1F);

  /// Text on the yellow highlight, in both modes.
  static const Color onHighlight = Color(0xFF10201A);

  /// A tile or secondary button that sits on a dark card, sheet or dialog.
  static const Color raisedTileDark = Color(0xFF2A2A2A);
  static const Color progressTrackDark = Color(0xFF2E2E2E);

  /// Club brand colours (icons on them are always white).
  static const Color austpic = Color(0xFF2456E6);
  static const Color austidc = Color(0xFF6B2149);
  static const Color austrc = Color(0xFF0B6B74);
}

/// Corner radii defined by the Amraust design system.
abstract final class AmraustRadii {
  static const double tile = 14;
  static const double field = 16;
  static const double card = 22;
  static const double hero = 24;
  static const double rowHighlight = 24;
  static const double sheetTop = 30;
  static const double dialog = 32;
  static const double pill = 999;

  /// Uneven highlighter radii matching DESIGN.md (TL 3, TR 8, BR 4, BL 7).
  static const BorderRadius highlighter = BorderRadius.only(
    topLeft: Radius.circular(3),
    topRight: Radius.circular(8),
    bottomRight: Radius.circular(4),
    bottomLeft: Radius.circular(7),
  );

  /// Larger uneven highlighter radii for 32dp Home countdown badges.
  static const BorderRadius highlighterLarge = BorderRadius.only(
    topLeft: Radius.circular(5),
    topRight: Radius.circular(12),
    bottomRight: Radius.circular(6),
    bottomLeft: Radius.circular(10),
  );
}

/// Spacing constants defined by the Amraust design system.
abstract final class AmraustSpacing {
  static const double pageSide = 20;
  static const double rowGap = 14;
  static const double rowVertical = 9;
  static const double betweenCards = 12;
  static const double sectionTop = 24;
  static const double sectionBottom = 6;
}

/// Fixed component sizes defined by the Amraust design system.
abstract final class AmraustSizes {
  static const double leadTileWidth = 66;
  static const double leadTileHeight = 52;
  static const double iconTile = 50;
  static const double buttonHeight = 54;
  static const double smallButtonHeight = 44;
  static const double chipHeight = 44;
  static const double fieldHeight = 50;
  static const double touchMin = 44;
  static const double tabletRail = 96;
  static const double tabletDialog = 520;
  static const double bannerHeight = 178;
  static const double icon = 24;
}

/// Motion timings defined by the Amraust design system.
abstract final class AmraustMotion {
  static const Duration bannerEvery = Duration(seconds: 2);
  static const Duration bannerSlide = Duration(milliseconds: 450);
  static const Duration bannerDot = Duration(milliseconds: 300);
  static const Curve curve = Curves.ease;
}

/// Legacy palette facade kept while screens migrate to [AmraustPalette] and
/// [AppSemanticColors]. Base values map directly to [AmraustPalette].
abstract final class AppPalette {
  static const Color primaryLight = AmraustPalette.fillLight;
  static const Color primaryDark = AmraustPalette.actionDark;
  static const Color onPrimaryDark = AmraustPalette.onHighlight;

  static const Color secondaryLight = Color(0xFF0284C7);
  static const Color secondaryDark = Color(0xFF38BDF8);

  static const Color tertiaryLight = Color(0xFFD97706);
  static const Color tertiaryDark = Color(0xFFFBBF24);

  // Light surfaces
  static const Color canvasLight = AmraustPalette.canvasLight;
  static const Color cardLight = AmraustPalette.cardLight;
  static const Color subtleLight = AmraustPalette.tintLight;
  static const Color outlineLight = AmraustPalette.hairlineLight;
  static const Color inkLight = AmraustPalette.inkLight;
  static const Color mutedInkLight = AmraustPalette.inkMutedLight;

  // Dark surfaces (true black per Amraust DESIGN.md)
  static const Color canvasDark = AmraustPalette.canvasDark;
  static const Color cardDark = AmraustPalette.cardDark;
  static const Color subtleDark = AmraustPalette.tintDark;
  static const Color outlineDark = AmraustPalette.hairlineDark;
  static const Color inkDark = AmraustPalette.inkDark;
  static const Color mutedInkDark = AmraustPalette.inkMutedDark;
}

/// 8-point spacing scale used by legacy screens and components.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Corner radii used by legacy screens and components.
abstract final class AppRadius {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 28;
  static const double pill = 999;
}

/// Motion durations used by legacy screens and components.
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
}
