import 'package:flutter/material.dart';

/// Paleta de Promptea: negro con matices, azules y destellos dorados.
class AppColors {
  static const background = Color(0xFF05070D);
  static const surface = Color(0xFF0B1220);
  static const surfaceHigh = Color(0xFF121C30);
  static const border = Color(0xFF1C2A45);

  static const blue100 = Color(0xFFB9DAFF);
  static const blue300 = Color(0xFF5CA8FF);
  static const blue500 = Color(0xFF2F7BF5);
  static const blue700 = Color(0xFF1748A8);
  static const blue900 = Color(0xFF0A2463);

  static const gold = Color(0xFFE9C46A);
  static const goldDeep = Color(0xFFB8892B);

  static const text = Color(0xFFE8EEF9);
  static const textMuted = Color(0xFF8C9BB5);
  static const danger = Color(0xFFE5484D);
  static const success = Color(0xFF3DD68C);

  static Color kindColor(bool isError) => isError ? gold : blue300;
}

/// Duraciones de las animaciones, en un solo lugar.
class AppDurations {
  static const fast = Duration(milliseconds: 200);
  static const normal = Duration(milliseconds: 350);
  static const slow = Duration(milliseconds: 600);
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.blue500,
    onPrimary: Colors.white,
    secondary: AppColors.gold,
    onSecondary: AppColors.background,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.danger,
  );

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    canvasColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: AppColors.text,
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      hintStyle: const TextStyle(color: Color(0xFF55647F)),
      labelStyle: const TextStyle(color: AppColors.textMuted),
      floatingLabelStyle: const TextStyle(color: AppColors.gold),
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.gold, 1.4),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.blue500,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.gold,
        side: const BorderSide(color: AppColors.goldDeep),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: TextStyle(color: AppColors.text),
      actionTextColor: AppColors.gold,
      behavior: SnackBarBehavior.floating,
    ),
    dividerColor: AppColors.border,
  );
}
