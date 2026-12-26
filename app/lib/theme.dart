import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'ui/backdrop.dart';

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

/// The purple glow behind every page of the approved design.
const pageBackground = BoxDecoration(
  color: C.bg,
  image: DecorationImage(image: AssetImage('assets/ui/bg.webp'), fit: BoxFit.cover, alignment: Alignment.topCenter),
);

/// Puts [pageBackground] behind each route, so plain screens get it without changing them.
class _PageWithBackground extends PageTransitionsBuilder {
  const _PageWithBackground(this.motion);
  final PageTransitionsBuilder motion;
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      motion.buildTransitions(route, context, animation, secondaryAnimation, Stack(fit: StackFit.expand, children: [const Backdrop(), BackdropScope(child: child)]));
}

ThemeData buildTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Jost');
  final text = base.textTheme.apply(bodyColor: C.text, displayColor: C.text);
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: _PageWithBackground(FadeUpwardsPageTransitionsBuilder()),
      TargetPlatform.iOS: _PageWithBackground(CupertinoPageTransitionsBuilder()),
    }),
    textTheme: text,
    colorScheme: const ColorScheme.dark(primary: C.gold, secondary: C.emerald, error: C.ruby, surface: C.panel, onPrimary: Color(0xFF1A1206)),
    // the round glass back button of the approved design, on every page
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(center: Alignment(-.3, -.5), colors: [Color(0x40FFFFFF), Color(0x10FFFFFF)]),
          border: Border.fromBorderSide(BorderSide(color: Color(0x30FFFFFF))),
          boxShadow: [BoxShadow(color: Color(0x66000000), offset: Offset(0, 3))],
        ),
        child: const Icon(Icons.chevron_left_rounded, color: C.text, size: 24),
      ),
    ),
    appBarTheme: const AppBarTheme(
      toolbarHeight: 66,
      titleSpacing: 8,
      leadingWidth: 64,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'Cinzel', fontSize: 23, fontWeight: FontWeight.w700, color: Color(0xFFFFE2A6)),
      foregroundColor: C.text,
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: C.gold, foregroundColor: const Color(0xFF231604), shape: const StadiumBorder(), textStyle: _buttonText)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: C.gold, foregroundColor: const Color(0xFF231604), shape: const StadiumBorder(), textStyle: _buttonText)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: C.text, side: const BorderSide(color: Color(0x59E8C47C)), shape: const StadiumBorder(), textStyle: _buttonText)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.gold, shape: const StadiumBorder(), textStyle: _buttonText)),
    cardTheme: CardThemeData(color: const Color(0xE6170F24), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: Color(0x2EB27CFF)))),
    listTileTheme: ListTileThemeData(iconColor: C.gold, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.gold),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? const Color(0xFF231604) : C.mute),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.gold : const Color(0x14FFFFFF)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0x0AFFFFFF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.gold)),
      labelStyle: const TextStyle(color: C.mute),
      hintStyle: const TextStyle(color: C.mute),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Color(0xFF140F18), showDragHandle: true, shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30)), side: BorderSide(color: Color(0x1AFFFFFF)))),
    dialogTheme: DialogThemeData(backgroundColor: C.panel, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: Color(0x2EB27CFF)))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: C.card, contentTextStyle: TextStyle(fontFamily: 'Jost', color: C.text)),
    dividerColor: C.line,
    chipTheme: base.chipTheme.copyWith(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), backgroundColor: C.card, selectedColor: const Color(0xFF3A2E17), side: const BorderSide(color: C.line), labelStyle: const TextStyle(fontFamily: 'Jost', color: C.text), checkmarkColor: C.gold),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.panel,
      indicatorColor: const Color(0xFF3A2E17),
      labelTextStyle: WidgetStatePropertyAll(const TextStyle(fontFamily: 'Jost', fontSize: 11, color: C.mute)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? C.gold : C.mute)),
    ),
    tabBarTheme: const TabBarThemeData(labelColor: C.gold, unselectedLabelColor: C.mute, indicatorColor: C.gold, dividerColor: Colors.transparent),
  );
}

const _buttonText = TextStyle(fontFamily: 'Jost', fontWeight: FontWeight.w800, fontSize: 14);
