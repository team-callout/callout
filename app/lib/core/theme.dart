import 'package:flutter/material.dart';

/// 와이어프레임의 회색조 팔레트를 그대로 옮김. 디자인이 정해지면 여기만 바꾼다.
class AppColors {
  static const ink = Color(0xFF1A1A1A);
  static const sub = Color(0xFF5C5C5C);
  static const dash = Color(0xFF9A9A9A);
  static const line = Color(0xFFD0D0D0);
  static const fill = Color(0xFFE6E6E6);
  static const divider = Color(0xFFEBEBEB);
  static const soft = Color(0xFFF2F2F2);
  static const softer = Color(0xFFF7F7F7);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.ink).copyWith(
    primary: AppColors.ink,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: AppColors.ink,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.white,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
    ),
    inputDecorationTheme: InputDecorationTheme(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.dash),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.dash),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.ink, width: 1.5),
      ),
    ),
  );
}

class AppText {
  static const h1 = TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.ink);
  static const h2 = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.ink);
  static const body = TextStyle(fontSize: 15, color: AppColors.ink);
  static const caption = TextStyle(fontSize: 13, color: AppColors.sub, height: 1.5);
  static const small = TextStyle(fontSize: 12, color: AppColors.sub, height: 1.6);
}
