import 'package:flutter/material.dart';


import '../domain/task.dart';

class AppColors {
  static const violet = Color(0xFF7C5CFC);
  static const lavender = Color(0xFF9F7BFF);

  static Color priority(Priority p) => switch (p) {
        Priority.urgent => const Color(0xFFE5484D),
        Priority.high => const Color(0xFFF76808),
        Priority.medium => const Color(0xFF7C5CFC),
        Priority.low => const Color(0xFF30A46C),
      };
}

class AppTheme {
  static const accents = [AppColors.violet, Color(0xFF006B62), Color(0xFF245BD6),
      Color(0xFFAB3764), Color(0xFFA74A09)];
  static const labels = ['Lavender','Jade','Ocean','Rose','Amber'];
  static ThemeData build(Brightness b, int accent) {
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: accents[accent], brightness: b)
        .copyWith(surface: dark ? const Color(0xFF181D33) : Colors.white);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
    return base.copyWith(
      scaffoldBackgroundColor: dark ? const Color(0xFF0E1224) : const Color(0xFFF7F5FA),

      appBarTheme: AppBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            fontSize: 22, fontWeight: FontWeight.w700, color: scheme.onSurface),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: dark ? const Color(0xFF222844) : const Color(0xFFF0EDF7),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}
