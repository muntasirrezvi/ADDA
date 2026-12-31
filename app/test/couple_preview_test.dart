// The top of a profile that has a CP, on a normal and a narrow phone.
//   flutter test --update-goldens test/couple_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/ui/couple.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('couple', (t) async {
    final font = FontLoader('Jost')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Jost-700.ttf').readAsBytesSync())));
    await font.load();
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    Widget face(Color ring, Color fill) => Container(width: 100, height: 100, decoration: BoxDecoration(shape: BoxShape.circle, color: fill, border: Border.all(color: ring, width: 3)));
    // decode the pictures first, outside the test clock (the ring is animated)
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      for (final a in ['cp-ring', 'x-cphearts']) {
        await precacheImage(AssetImage('assets/ui/$a.webp'), t.element(find.byType(SizedBox))).timeout(const Duration(seconds: 10), onTimeout: () {});
      }
    });
    for (final (file, width) in [('couple', 390.0), ('couple_small', 300.0)]) {
      t.view.physicalSize = Size(width, 260) * 3;
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
        home: Scaffold(
          backgroundColor: const Color(0xFF141016),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              CoupleHeader(owner: face(const Color(0xFFE8C47C), const Color(0xFFCAA47A)), partner: face(const Color(0xFFFF7AAE), const Color(0xFF8A6A58))),
              const SizedBox(height: 8),
              IdPill('6558547', onCopy: () {}),
              const SizedBox(height: 10),
              const CpBanner(level: 3, name: 'A rather long partner name', days: 45),
            ]),
          ),
        ),
      ));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
      expect(t.takeException(), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$file.png'));
    }
    await t.pumpWidget(const SizedBox());
  });
}
