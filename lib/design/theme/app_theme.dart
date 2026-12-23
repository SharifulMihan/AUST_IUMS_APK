import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import 'app_semantic_colors.dart';

/// Material 3 light & dark themes tailored for AUST IUMS Companion.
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

    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppPalette.primaryLight,
      brightness: brightness,
      primary: isDark ? AppPalette.primaryDark : AppPalette.primaryLight,
      onPrimary: isDark ? AppPalette.onPrimaryDark : Colors.white,
      secondary: isDark ? AppPalette.secondaryDark : AppPalette.secondaryLight,
      tertiary: isDark ? AppPalette.tertiaryDark : AppPalette.tertiaryLight,
      surface: isDark ? AppPalette.canvasDark : AppPalette.canvasLight,
      surfaceContainerLowest: isDark ? AppPalette.cardDark : Colors.white,
      surfaceContainerLow: isDark ? AppPalette.cardDark : AppPalette.cardLight,
      surfaceContainer: isDark ? AppPalette.subtleDark : AppPalette.subtleLight,
      outline: isDark ? AppPalette.outlineDark : AppPalette.outlineLight,
      outlineVariant: isDark ? AppPalette.outlineDark : AppPalette.outlineLight,
    );

    final ink = isDark ? AppPalette.inkDark : AppPalette.inkLight;
    final mutedInk = isDark
        ? AppPalette.mutedInkDark
        : AppPalette.mutedInkLight;

    final baseTextTheme = ThemeData(
      brightness: brightness,
      useMaterial3: true,
    ).textTheme;

    final textTheme = baseTextTheme
        .copyWith(
          displaySmall: baseTextTheme.displaySmall?.copyWith(
            fontSize: 34,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
            height: 1.15,
            color: ink,
          ),
          headlineSmall: baseTextTheme.headlineSmall?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: ink,
          ),
          titleLarge: baseTextTheme.titleLarge?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: ink,
          ),
          titleMedium: baseTextTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
          titleSmall: baseTextTheme.titleSmall?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
          bodyLarge: baseTextTheme.bodyLarge?.copyWith(
            fontSize: 15,
            height: 1.45,
            color: ink,
          ),
          bodyMedium: baseTextTheme.bodyMedium?.copyWith(
            fontSize: 14,
            height: 1.45,
            color: ink,
          ),
          bodySmall: baseTextTheme.bodySmall?.copyWith(
            fontSize: 12.5,
            height: 1.4,
            color: mutedInk,
          ),
          labelLarge: baseTextTheme.labelLarge?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
          labelMedium: baseTextTheme.labelMedium?.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
            color: mutedInk,
          ),
          labelSmall: baseTextTheme.labelSmall?.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: mutedInk,
          ),
        )
        .apply(bodyColor: ink, displayColor: ink);

    final cardColor = isDark ? AppPalette.cardDark : AppPalette.cardLight;
    final canvasColor = isDark
        ? AppPalette.canvasDark
        : AppPalette.canvasLight;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: canvasColor,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[semantic],
      appBarTheme: AppBarTheme(
        backgroundColor: canvasColor,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: semantic.cardBorder),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 70,
        indicatorColor: colorScheme.primary.withValues(
          alpha: isDark ? 0.22 : 0.12,
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colorScheme.primary : mutedInk,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? colorScheme.primary : mutedInk,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppPalette.subtleDark : AppPalette.subtleLight,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: semantic.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: semantic.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: semantic.danger),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          side: BorderSide(color: semantic.cardBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: semantic.subtleSurface,
        selectedColor: colorScheme.primary.withValues(
          alpha: isDark ? 0.25 : 0.14,
        ),
        side: BorderSide(color: semantic.cardBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        labelStyle: textTheme.labelMedium,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: semantic.cardBorder,
        thickness: 1,
        space: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          final disabled = states.contains(WidgetState.disabled);
          if (disabled) {
            return isDark ? const Color(0xFF4B6358) : const Color(0xFF9FB0A7);
          }
          if (selected) {
            return isDark ? AppPalette.onPrimaryDark : Colors.white;
          }
          return isDark ? const Color(0xFFA7BDB1) : const Color(0xFF5A7165);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          final disabled = states.contains(WidgetState.disabled);
          if (disabled) {
            return isDark ? const Color(0xFF172720) : const Color(0xFFE6EEE9);
          }
          if (selected) {
            return colorScheme.primary;
          }
          return isDark ? const Color(0xFF1A2D25) : const Color(0xFFE6EFEA);
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          final disabled = states.contains(WidgetState.disabled);
          if (disabled) {
            return isDark ? const Color(0xFF283D33) : const Color(0xFFD0DDD6);
          }
          if (selected) {
            return Colors.transparent;
          }
          return isDark ? const Color(0xFF4D685B) : const Color(0xFF9BB0A4);
        }),
        trackOutlineWidth: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? 0.0 : 1.5;
        }),
      ),
    );
  }
}
