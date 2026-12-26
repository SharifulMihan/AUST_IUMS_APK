import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import 'app_semantic_colors.dart';
import 'app_typography.dart';

/// Flat, calm light & true-black dark themes for Amraust.
abstract final class AppTheme {
  static ThemeData get light => _buildTheme(Brightness.light);
  static ThemeData get dark => _buildTheme(Brightness.dark);

  /// Applies tabular lining figures so CGPA, times, and BDT amounts align cleanly.
  static TextStyle tabularNumbersStyle(TextStyle base) {
    return base.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final semantic = isDark ? AppSemanticColors.dark : AppSemanticColors.light;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: isDark ? AmraustPalette.actionDark : AmraustPalette.fillLight,
      onPrimary: isDark ? AmraustPalette.onHighlight : Colors.white,
      primaryContainer: semantic.tint,
      onPrimaryContainer: semantic.action,
      secondary: isDark ? AppPalette.secondaryDark : AppPalette.secondaryLight,
      onSecondary: isDark ? AmraustPalette.canvasDark : Colors.white,
      secondaryContainer: semantic.infoContainer,
      onSecondaryContainer: semantic.info,
      tertiary: isDark ? AppPalette.tertiaryDark : AppPalette.tertiaryLight,
      onTertiary: isDark ? AmraustPalette.canvasDark : Colors.white,
      tertiaryContainer: semantic.warningContainer,
      onTertiaryContainer: semantic.warning,
      error: semantic.danger,
      onError: isDark ? AmraustPalette.canvasDark : Colors.white,
      errorContainer: semantic.dangerTint,
      onErrorContainer: semantic.danger,
      surface: semantic.canvas,
      onSurface: semantic.ink,
      onSurfaceVariant: semantic.inkMuted,
      surfaceContainerLowest: semantic.surface,
      surfaceContainerLow: semantic.card,
      surfaceContainer: semantic.tint,
      surfaceContainerHigh: semantic.raisedTile,
      surfaceContainerHighest: semantic.raisedTile,
      outline: semantic.inkMuted,
      outlineVariant: semantic.hairline,
      shadow: Colors.transparent,
      scrim: semantic.scrim,
    );

    final ink = semantic.ink;
    final mutedInk = semantic.inkMuted;

    final textTheme = TextTheme(
      displaySmall: AmraustText.tabTitle(isTablet: true, color: ink),
      headlineMedium: AmraustText.tabTitle(isTablet: false, color: ink),
      headlineSmall: AmraustText.pageTitle(isTablet: false, color: ink),
      titleLarge: AmraustText.sectionTitle(color: ink),
      titleMedium: AmraustText.rowTitle(color: ink),
      titleSmall: AmraustText.style(
        size: 15.5,
        weight: FontWeight.w600,
        height: 1.25,
        color: ink,
      ),
      bodyLarge: AmraustText.body(color: ink),
      bodyMedium: AmraustText.style(
        size: 15,
        weight: FontWeight.w400,
        height: 1.4,
        color: ink,
      ),
      bodySmall: AmraustText.rowSubtitle(color: mutedInk),
      labelLarge: AmraustText.button(color: ink),
      labelMedium: AmraustText.style(
        size: 13.5,
        weight: FontWeight.w600,
        height: 1.2,
        color: mutedInk,
      ),
      labelSmall: AmraustText.style(
        size: 12,
        weight: FontWeight.w600,
        height: 1.2,
        color: mutedInk,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AmraustText.fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: semantic.canvas,
      canvasColor: semantic.canvas,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[semantic],
      appBarTheme: AppBarTheme(
        backgroundColor: semantic.canvas,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AmraustText.pageTitle(isTablet: false, color: ink),
      ),
      cardTheme: CardThemeData(
        color: semantic.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.card),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: semantic.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AmraustRadii.sheetTop),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: semantic.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.dialog),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? semantic.canvas : semantic.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return AmraustText.navLabel(
            active: selected,
            color: selected ? semantic.action : semantic.inkMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 25,
            color: selected ? semantic.action : semantic.inkMuted,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: semantic.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.field),
          borderSide: BorderSide(color: semantic.inkMuted, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.field),
          borderSide: BorderSide(color: semantic.inkMuted, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.field),
          borderSide: BorderSide(color: semantic.action, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.field),
          borderSide: BorderSide(color: semantic.danger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.field),
          borderSide: BorderSide(color: semantic.danger, width: 1.5),
        ),
        hintStyle: AmraustText.body(color: semantic.inkMuted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: semantic.fill,
          foregroundColor: semantic.onFill,
          elevation: 0,
          minimumSize: const Size(0, AmraustSizes.buttonHeight),
          shape: const StadiumBorder(),
          textStyle: AmraustText.button(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: semantic.tint,
          foregroundColor: semantic.action,
          elevation: 0,
          side: BorderSide.none,
          minimumSize: const Size(0, AmraustSizes.buttonHeight),
          shape: const StadiumBorder(),
          textStyle: AmraustText.button(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: semantic.action,
          minimumSize: const Size(
            AmraustSizes.touchMin,
            AmraustSizes.touchMin,
          ),
          textStyle: AmraustText.button(),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: semantic.tint,
        selectedColor: semantic.fill,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: AmraustText.chip(color: ink),
        secondaryLabelStyle: AmraustText.chip(color: semantic.onFill),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      dividerTheme: DividerThemeData(
        color: semantic.hairline,
        thickness: 1,
        space: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          final disabled = states.contains(WidgetState.disabled);
          if (disabled) {
            return semantic.inkMuted.withValues(alpha: 0.5);
          }
          return Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          final disabled = states.contains(WidgetState.disabled);
          if (disabled) {
            return semantic.raisedTile.withValues(alpha: 0.5);
          }
          if (selected) {
            return semantic.fill;
          }
          return isDark ? AmraustPalette.progressTrackDark : semantic.progressTrack;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        trackOutlineWidth: WidgetStateProperty.all(0),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? semantic.raisedTile : semantic.ink,
        contentTextStyle: AmraustText.body(
          color: isDark ? semantic.ink : Colors.white,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AmraustRadii.field),
        ),
      ),
    );
  }
}
