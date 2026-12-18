import 'package:material_ui/material_ui.dart';

/// Core color palette inspired by AUST's official academic emerald identity.
abstract final class AppPalette {
  static const Color primaryLight = Color(0xFF0A6836);
  static const Color primaryDark = Color(0xFF6EE7A8);
  static const Color onPrimaryDark = Color(0xFF052E16);

  static const Color secondaryLight = Color(0xFF0284C7);
  static const Color secondaryDark = Color(0xFF38BDF8);

  static const Color tertiaryLight = Color(0xFFD97706);
  static const Color tertiaryDark = Color(0xFFFBBF24);

  // Light surfaces
  static const Color canvasLight = Color(0xFFF5F8F6);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color subtleLight = Color(0xFFEDF3EF);
  static const Color outlineLight = Color(0xFFD9E5DE);
  static const Color inkLight = Color(0xFF0F172A);
  static const Color mutedInkLight = Color(0xFF4F6258);

  // Dark surfaces
  static const Color canvasDark = Color(0xFF09110E);
  static const Color cardDark = Color(0xFF101C17);
  static const Color subtleDark = Color(0xFF172720);
  static const Color outlineDark = Color(0xFF23382E);
  static const Color inkDark = Color(0xFFF1F5F3);
  static const Color mutedInkDark = Color(0xFF94A89E);

  // Executive Slate-Emerald palette for the Home student identity header.
  static const List<Color> headerGradientLight = <Color>[
    Color(0xFF0F1E2E), // Deep Academic Slate-Navy
    Color(0xFF10313A), // Midnight Pine-Teal
    Color(0xFF0A4F3C), // AUST Heritage Deep Emerald
  ];

  static const List<Color> headerGradientDark = <Color>[
    Color(0xFF132436), // Elevated Slate-Navy
    Color(0xFF143840), // Elevated Pine-Teal
    Color(0xFF0E533F), // Elevated Deep Emerald
  ];

  static const Color headerAccentMint = Color(0xFFA7F3D0);
  static const Color headerEmeraldGlow = Color(0xFF34D399);
  static const Color headerSkyGlow = Color(0xFF38BDF8);
  static const Color headerShadow = Color(0xFF0F1E2E);

  // Six harmonious course accent colors for Routine & Attendance cards.
  static const List<Color> courseAccentsLight = <Color>[
    Color(0xFF0A6836), // AUST Emerald
    Color(0xFF0284C7), // Sky
    Color(0xFF0D9488), // Teal
    Color(0xFF7C3AED), // Violet
    Color(0xFFD97706), // Amber
    Color(0xFFBE185D), // Rose
  ];

  static const List<Color> courseAccentsDark = <Color>[
    Color(0xFF6EE7A8),
    Color(0xFF38BDF8),
    Color(0xFF2DD4BF),
    Color(0xFFA78BFA),
    Color(0xFFFBBF24),
    Color(0xFFF472B6),
  ];

  static Color courseAccent(int index, Brightness brightness) {
    final list = brightness == Brightness.dark
        ? courseAccentsDark
        : courseAccentsLight;
    final safeIndex = index.abs() % list.length;
    return list[safeIndex];
  }
}

/// 8-point spacing scale used consistently across screens and components.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Corner radii aligned with Material 3 calm rounded surfaces.
abstract final class AppRadius {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 28;
  static const double pill = 999;
}

/// Motion durations that feel crisp and responsive.
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
}
