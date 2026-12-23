import 'package:flutter/material.dart';

class C {
  static const bg = Color(0xFF07060A);
  static const panel = Color(0xFF120D1C);
  static const card = Color(0xFF1A1228);
  static const line = Color(0x1FFFFFFF);
  static const text = Color(0xFFF6EFE3);
  static const mute = Color(0xFFA69B8B);
  static const gold = Color(0xFFE8C47C);
  static const gold2 = Color(0xFFA8792F);
  static const emerald = Color(0xFF2A9D7F);
  static const ruby = Color(0xFFFF4F7B);
  static const goldGrad = LinearGradient(colors: [Color(0xFFFFF1C9), Color(0xFFE8C47C), Color(0xFFA8792F)], stops: [0, .45, 1], begin: Alignment.topLeft, end: Alignment.bottomRight);
}

TextStyle serif(double size, {Color color = C.text, FontWeight weight = FontWeight.w700}) =>
    TextStyle(fontFamily: 'Cinzel', fontSize: size, color: color, fontWeight: weight);

ThemeData buildTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Jost');
  final text = base.textTheme.apply(bodyColor: C.text, displayColor: C.text);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    textTheme: text,
    colorScheme: const ColorScheme.dark(primary: C.gold, secondary: C.emerald, error: C.ruby, surface: C.panel, onPrimary: Color(0xFF1A1206)),
    appBarTheme: AppBarTheme(backgroundColor: C.bg, elevation: 0, centerTitle: false, titleTextStyle: serif(22), foregroundColor: C.text),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF0D0916),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.gold)),
      labelStyle: const TextStyle(color: C.mute),
      hintStyle: const TextStyle(color: C.mute),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: C.panel, showDragHandle: true, shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
    dialogTheme: DialogThemeData(backgroundColor: C.panel, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: C.card, contentTextStyle: TextStyle(color: C.text)),
    dividerColor: C.line,
    chipTheme: base.chipTheme.copyWith(backgroundColor: C.card, selectedColor: const Color(0xFF3A2E17), side: const BorderSide(color: C.line), labelStyle: const TextStyle(color: C.text)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.panel,
      indicatorColor: const Color(0xFF3A2E17),
      labelTextStyle: WidgetStatePropertyAll(const TextStyle(fontFamily: 'Jost', fontSize: 11, color: C.mute)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? C.gold : C.mute)),
    ),
    tabBarTheme: const TabBarThemeData(labelColor: C.gold, unselectedLabelColor: C.mute, indicatorColor: C.gold, dividerColor: Colors.transparent),
  );
}
