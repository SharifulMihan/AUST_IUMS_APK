import 'package:material_ui/material_ui.dart';

/// Core color tokens matching AUST IUMS Companion's academic emerald identity.
abstract final class AdminPalette {
  static const Color primaryLight = Color(0xFF0A6836);
  static const Color primaryDark = Color(0xFF6EE7A8);
  static const Color onPrimaryDark = Color(0xFF052E16);

  static const Color secondaryLight = Color(0xFF0284C7);
  static const Color secondaryDark = Color(0xFF38BDF8);

  static const Color canvasLight = Color(0xFFF5F8F6);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color subtleLight = Color(0xFFEDF3EF);
  static const Color outlineLight = Color(0xFFD9E5DE);
  static const Color inkLight = Color(0xFF0F172A);
  static const Color mutedInkLight = Color(0xFF4F6258);

  static const Color canvasDark = Color(0xFF09110E);
  static const Color cardDark = Color(0xFF101C17);
  static const Color subtleDark = Color(0xFF172720);
  static const Color outlineDark = Color(0xFF23382E);
  static const Color inkDark = Color(0xFFF1F5F3);
  static const Color mutedInkDark = Color(0xFF94A89E);

  static const List<Color> headerGradientLight = <Color>[
    Color(0xFF0F1E2E),
    Color(0xFF10313A),
    Color(0xFF0A4F3C),
  ];

  static const List<Color> headerGradientDark = <Color>[
    Color(0xFF132436),
    Color(0xFF143840),
    Color(0xFF0E533F),
  ];

  static const Color accentMint = Color(0xFFA7F3D0);
  static const Color emeraldGlow = Color(0xFF34D399);
}

@immutable
class AdminSemanticColors extends ThemeExtension<AdminSemanticColors> {
  const AdminSemanticColors({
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

  static const AdminSemanticColors light = AdminSemanticColors(
    success: Color(0xFF15803D),
    successContainer: Color(0xFFDCFCE7),
    warning: Color(0xFFB45309),
    warningContainer: Color(0xFFFEF3C7),
    danger: Color(0xFFB91C1C),
    dangerContainer: Color(0xFFFEE2E2),
    info: Color(0xFF0369A1),
    infoContainer: Color(0xFFE0F2FE),
    cardBorder: AdminPalette.outlineLight,
    subtleSurface: AdminPalette.subtleLight,
  );

  static const AdminSemanticColors dark = AdminSemanticColors(
    success: Color(0xFF4ADE80),
    successContainer: Color(0xFF0F2E1E),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF332308),
    danger: Color(0xFFF87171),
    dangerContainer: Color(0xFF3A1317),
    info: Color(0xFF38BDF8),
    infoContainer: Color(0xFF0D283D),
    cardBorder: AdminPalette.outlineDark,
    subtleSurface: AdminPalette.subtleDark,
  );

  @override
  AdminSemanticColors copyWith({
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
    return AdminSemanticColors(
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
  AdminSemanticColors lerp(
    covariant ThemeExtension<AdminSemanticColors>? other,
    double t,
  ) {
    if (other is! AdminSemanticColors) return this;
    return AdminSemanticColors(
      success: Color.lerp(success, other.success, t)!,
      successContainer: Color.lerp(successContainer, other.successContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerContainer: Color.lerp(dangerContainer, other.dangerContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
    );
  }
}

extension AdminThemeX on BuildContext {
  AdminSemanticColors get semantic =>
      Theme.of(this).extension<AdminSemanticColors>() ?? AdminSemanticColors.light;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get textTheme => Theme.of(this).textTheme;
}

abstract final class AdminTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static TextStyle tabular(TextStyle base) => base.copyWith(
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final semantic = isDark ? AdminSemanticColors.dark : AdminSemanticColors.light;
    final ink = isDark ? AdminPalette.inkDark : AdminPalette.inkLight;
    final muted = isDark ? AdminPalette.mutedInkDark : AdminPalette.mutedInkLight;
    final card = isDark ? AdminPalette.cardDark : AdminPalette.cardLight;
    final canvas = isDark ? AdminPalette.canvasDark : AdminPalette.canvasLight;
    final subtle = isDark ? AdminPalette.subtleDark : AdminPalette.subtleLight;

    final scheme = ColorScheme.fromSeed(
      seedColor: AdminPalette.primaryLight,
      brightness: brightness,
      primary: isDark ? AdminPalette.primaryDark : AdminPalette.primaryLight,
      onPrimary: isDark ? AdminPalette.onPrimaryDark : Colors.white,
      secondary: isDark ? AdminPalette.secondaryDark : AdminPalette.secondaryLight,
      surface: canvas,
      surfaceContainerLowest: card,
      surfaceContainerLow: card,
      surfaceContainer: subtle,
      outline: semantic.cardBorder,
      outlineVariant: semantic.cardBorder,
    );

    final baseText = ThemeData(brightness: brightness, useMaterial3: true).textTheme;
    final textTheme = baseText
        .copyWith(
          displaySmall: baseText.displaySmall?.copyWith(
            fontSize: 32,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
          ),
          headlineSmall: baseText.headlineSmall?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
          titleLarge: baseText.titleLarge?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          titleMedium: baseText.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          titleSmall: baseText.titleSmall?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          bodySmall: baseText.bodySmall?.copyWith(
            fontSize: 12.5,
            color: muted,
          ),
          labelMedium: baseText.labelMedium?.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: muted,
          ),
        )
        .apply(bodyColor: ink, displayColor: ink);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[semantic],
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: semantic.cardBorder),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 70,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.22 : 0.12),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.primary : muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? scheme.primary : muted,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: subtle,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: semantic.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: semantic.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          side: BorderSide(color: semantic.cardBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: subtle,
        selectedColor: scheme.primary.withValues(alpha: isDark ? 0.25 : 0.14),
        side: BorderSide(color: semantic.cardBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: textTheme.labelMedium,
      ),
      dividerTheme: DividerThemeData(color: semantic.cardBorder, thickness: 1, space: 1),
    );
  }
}
