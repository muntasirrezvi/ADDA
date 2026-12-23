// Pictures of the signed-out screens at the prototype's phone size.
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/screens/auth_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugDisableShadows;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    if (File(f).existsSync()) l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

void main() {
  for (final (name, screen) in <(String, Widget)>[('login', const LoginScreen()), ('signup', const SignupScreen()), ('forgot', const ForgotScreen())]) {
    testWidgets(name, (t) async {
      SharedPreferences.setMockInitialValues({});
      await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
      await _font('Cinzel', [for (final w in [600, 700, 800]) 'assets/fonts/Cinzel-$w.ttf']);
      final root = Platform.environment['FLUTTER_ROOT'] ?? '';
      await _font('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
      debugDisableShadows = false;
      t.view.physicalSize = const Size(1170, 2532);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      await t.runAsync(() async {
        final ctx = t.element(find.byType(SizedBox).first);
        for (final n in ['bg', 'a-mic', 'a-lock', 'a-gift', 'a-shield18', 'a-av0', 'a-av1', 'a-av2', 'a-av3', 'a-av4', 'a-av5']) {
          await precacheImage(AssetImage('assets/ui/$n.webp'), ctx);
        }
      });
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Jost', useMaterial3: true), home: screen));
      await t.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$name.png'));
      await t.pumpWidget(const SizedBox());
      debugDisableShadows = true;
    });
  }
}
