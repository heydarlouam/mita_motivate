import "package:flutter/material.dart";

@immutable
class NeumorphicThemeData extends ThemeExtension<NeumorphicThemeData> {
  const NeumorphicThemeData({
    required this.background,
    required this.lightShadow,
    required this.darkShadow,
    required this.accent,
    required this.text,
    required this.mutedText,
  });

  final Color background;
  final Color lightShadow;
  final Color darkShadow;
  final Color accent;
  final Color text;
  final Color mutedText;

  // Exact palette used by the package example screens.
  static const light = NeumorphicThemeData(
    background: Color(0xFFE8EDF2),
    lightShadow: Colors.white,
    darkShadow: Color(0xFFB8C0CC),
    accent: Color(0xFF6C63FF),
    text: Color(0xFF2D3748),
    mutedText: Color(0xFF9EAFC2),
  );

  // A dark, low-glare interpretation with the same dual-shadow contrast.
  static const dark = NeumorphicThemeData(
    background: Color(0xFF252A32),
    lightShadow: Color(0xFF343B47),
    darkShadow: Color(0xFF171B22),
    accent: Color(0xFF9B91FF),
    text: Color(0xFFE7EAF0),
    mutedText: Color(0xFF9EA9B8),
  );

  @override
  NeumorphicThemeData copyWith({
    Color? background,
    Color? lightShadow,
    Color? darkShadow,
    Color? accent,
    Color? text,
    Color? mutedText,
  }) => NeumorphicThemeData(
    background: background ?? this.background,
    lightShadow: lightShadow ?? this.lightShadow,
    darkShadow: darkShadow ?? this.darkShadow,
    accent: accent ?? this.accent,
    text: text ?? this.text,
    mutedText: mutedText ?? this.mutedText,
  );

  @override
  NeumorphicThemeData lerp(ThemeExtension<NeumorphicThemeData>? other, double t) {
    if (other is! NeumorphicThemeData) return this;
    return NeumorphicThemeData(
      background: Color.lerp(background, other.background, t)!,
      lightShadow: Color.lerp(lightShadow, other.lightShadow, t)!,
      darkShadow: Color.lerp(darkShadow, other.darkShadow, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      text: Color.lerp(text, other.text, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
    );
  }
}
