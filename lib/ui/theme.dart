import 'package:flutter/material.dart';

class AppColors {
  static const bg = Color(0xFF121726);
  static const bgInput = Color(0xFF0F1423);
  static const card = Color(0xFF1A2135);
  static const card2 = Color(0xFF222B43);
  static const line = Color(0xFF2B3550);
  static const fg = Color(0xFFECE7DA);
  static const mut = Color(0xFF9AA1B6);
  static const acc = Color(0xFF58B98C);
  static const accSoft = Color(0x2858B98C);
  static const accFg = Color(0xFF0D1F17);
  static const income = Color(0xFF6FD08F);
  static const expense = Color(0xFFFF6B6B);
  static const warn = Color(0xFFFBBF24);
  static const barTop = Color(0xFF5B9BFF);
  static const barBot = Color(0xFF2F5FD6);
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.dark(
    brightness: Brightness.dark,
    primary: AppColors.acc,
    onPrimary: AppColors.accFg,
    secondary: AppColors.acc,
    surface: AppColors.card,
    onSurface: AppColors.fg,
    error: AppColors.expense,
    outline: AppColors.line,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.white.withOpacity(0.06)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.bgInput,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      labelStyle: const TextStyle(color: AppColors.mut, fontSize: 13),
      hintStyle: TextStyle(color: AppColors.mut.withOpacity(0.65), fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.acc, width: 1.5),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.acc,
        foregroundColor: AppColors.accFg,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.acc,
        side: BorderSide(color: AppColors.acc.withOpacity(0.5)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.card2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.card2,
      contentTextStyle: const TextStyle(color: AppColors.fg),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
  );
}

// 左右留白放在滚动区域里面，鼠标在两边也能滚轮滚动
EdgeInsets pagePadding(BuildContext context, double bottom) {
  final side = (MediaQuery.of(context).size.width - 900) / 2;
  final h = side > 14 ? side : 14.0;
  return EdgeInsets.fromLTRB(h, 8, h, bottom + 44); // 给左下角的同步按钮留位置
}
