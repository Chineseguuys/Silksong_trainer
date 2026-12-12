import 'package:flutter/material.dart';

class SilkColors {
  static const background = Color(0xFF0C1015);
  static const sidebar = Color(0xFF10161D);
  static const panel = Color(0xFF151C25);
  static const panelHigh = Color(0xFF1B2430);
  static const border = Color(0xFF283242);
  static const gold = Color(0xFFE7C27D);
  static const goldDim = Color(0xFF9C8455);
  static const thread = Color(0xFF8FD3C7);
  static const crimson = Color(0xFFD96C75);
  static const text = Color(0xFFE9E4D8);
  static const textDim = Color(0xFF94A0AE);
  static const green = Color(0xFF7CCf9A);
  static const amber = Color(0xFFE0A85C);
}

ThemeData buildSilkTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: SilkColors.background,
    colorScheme: const ColorScheme.dark(
      primary: SilkColors.gold,
      secondary: SilkColors.thread,
      surface: SilkColors.panel,
      error: SilkColors.crimson,
      onPrimary: Color(0xFF20180A),
      onSecondary: Color(0xFF081512),
      onSurface: SilkColors.text,
    ),
    fontFamilyFallback: const [
      'Noto Sans CJK SC',
      'Noto Sans SC',
      'Source Han Sans SC',
      'WenQuanYi Micro Hei',
      'sans-serif',
    ],
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: SilkColors.text,
      displayColor: SilkColors.text,
    ),
    dividerColor: SilkColors.border,
    cardTheme: CardThemeData(
      color: SilkColors.panel,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: SilkColors.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: SilkColors.panelHigh,
      contentTextStyle: const TextStyle(color: SilkColors.text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: SilkColors.gold,
      inactiveTrackColor: SilkColors.border,
      thumbColor: SilkColors.gold,
      overlayColor: SilkColors.gold.withValues(alpha: 0.15),
      trackHeight: 3,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? SilkColors.gold
            : SilkColors.textDim,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? SilkColors.gold.withValues(alpha: 0.35)
            : SilkColors.panelHigh,
      ),
      trackOutlineColor: WidgetStateProperty.all(SilkColors.border),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: SilkColors.gold),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SilkColors.gold,
        foregroundColor: const Color(0xFF20180A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: SilkColors.text,
        side: const BorderSide(color: SilkColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: SilkColors.panelHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: SilkColors.border),
      ),
      textStyle: const TextStyle(color: SilkColors.text, fontSize: 12),
    ),
  );
}
