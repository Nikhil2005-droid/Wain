import 'package:flutter/material.dart';

/// Responsive width breakpoints used across Wain's adaptive shell and grids.
abstract final class WainBreakpoints {
  static const double tablet = 600;
  static const double desktop = 900;
}

/// Consistent spacing scale (4px base unit).
abstract final class WainSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Consistent border radius tokens.
abstract final class WainRadii {
  static const double sm = 6;
  static const double md = 10;
  static const double lg = 14;
  static const double full = 999;
}

/// Semantic color tokens inspired by calm, high-contrast Linear/Notion surfaces.
@immutable
class WainColors extends ThemeExtension<WainColors> {
  const WainColors({
    required this.background,
    required this.sidebar,
    required this.surface,
    required this.surfaceSubtle,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.success,
    required this.warning,
    required this.danger,
  });

  final Color background;
  final Color sidebar;
  final Color surface;
  final Color surfaceSubtle;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color success;
  final Color warning;
  final Color danger;

  static const light = WainColors(
    background: Color(0xFFFAFAFA),
    sidebar: Color(0xFFF4F4F5),
    surface: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF4F4F6),
    border: Color(0xFFE4E4E7),
    borderStrong: Color(0xFFD4D4D8),
    textPrimary: Color(0xFF18181B),
    textSecondary: Color(0xFF52525B),
    textMuted: Color(0xFF71717A),
    accent: Color(0xFF4F46E5),
    accentSoft: Color(0xFFEEF2FF),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  );

  static const dark = WainColors(
    background: Color(0xFF0F1115),
    sidebar: Color(0xFF13161C),
    surface: Color(0xFF171A21),
    surfaceSubtle: Color(0xFF1E222B),
    border: Color(0xFF262B36),
    borderStrong: Color(0xFF353B48),
    textPrimary: Color(0xFFF4F4F5),
    textSecondary: Color(0xFFA1A1AA),
    textMuted: Color(0xFF71717A),
    accent: Color(0xFF818CF8),
    accentSoft: Color(0xFF1E223D),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
  );

  @override
  WainColors copyWith({
    Color? background,
    Color? sidebar,
    Color? surface,
    Color? surfaceSubtle,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentSoft,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return WainColors(
      background: background ?? this.background,
      sidebar: sidebar ?? this.sidebar,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  WainColors lerp(ThemeExtension<WainColors>? other, double t) {
    if (other is! WainColors) return this;
    return WainColors(
      background: Color.lerp(background, other.background, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

extension WainColorsContext on BuildContext {
  /// Returns the active [WainColors] theme extension, falling back to light.
  WainColors get wainColors =>
      Theme.of(this).extension<WainColors>() ?? WainColors.light;
}

/// Parses a `#RRGGBB` hex string safely into an opaque [Color].
Color parseHexColor(String hex, {Color fallback = const Color(0xFF4F46E5)}) {
  final cleaned = hex.replaceFirst('#', '').trim();
  if (cleaned.length != 6) return fallback;
  final value = int.tryParse(cleaned, radix: 16);
  if (value == null) return fallback;
  return Color(0xFF000000 | value);
}
