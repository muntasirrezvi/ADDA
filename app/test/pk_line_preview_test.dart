// The team PK line under the host: timer on the split, a score on each side.
//   flutter test --update-goldens test/pk_line_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/screens/pk.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pk_line', (t) async {
    final font = FontLoader('Jost')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Jost-700.ttf').readAsBytesSync())));
    await font.load();
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final pk = PkLive(1);
    pk.state.value = {
      'id': 1, 'mode': 'team', 'status': 'playing', 'ends_at': DateTime.now().add(const Duration(seconds: 40)).toIso8601String(),
      'red': {'score': 6069990, 'users': const []}, 'blue': {'score': 120000, 'users': const []}, 'top': const [],
    };
    for (final (file, width) in [('pk_line', 400.0), ('pk_line_small', 320.0)]) {
      t.view.physicalSize = Size(width, 260) * 3;
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
        home: Scaffold(
          backgroundColor: const Color(0xFF3A2614),
          body: Column(children: [
            const SizedBox(height: 20),
            const Text('Host                    Super Mic'),
            const SizedBox(height: 6),
            PkBar(pk: pk, mid: true),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(height: 160, width: double.infinity, child: PkSeatTint(pk: pk)),
            ),
          ]),
        ),
      ));
      await t.pump(const Duration(seconds: 1));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$file.png'));
    }
    await t.pumpWidget(const SizedBox());
  });
}
