// The five Room Rocket collect animations, a few moments of each.
//   flutter test --update-goldens test/rocket_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:adda/screens/rocket_show.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugDisableShadows;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (var level = 1; level <= 5; level++) {
    testWidgets('rocket_lv$level', timeout: const Timeout(Duration(minutes: 3)), (t) async {
      final font = FontLoader('Jost');
      for (final w in [400, 500, 700, 800, 900]) {
        font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Jost-$w.ttf').readAsBytesSync())));
      }
      await font.load();
      debugDisableShadows = false;
      t.view.physicalSize = const Size(360, 640) * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      late Map<String, ui.Image> images;
      await t.runAsync(() async => images = await loadRocketImages(level));
      for (final (i, sec) in const [.3, 3.6, 5.8, 6.4, 10.5].indexed) {
        await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
              child: RocketCollectShow(key: ValueKey('$level-$i'), level: level, coins: 192000, from: sec, images: Map.of(images).map((k, v) => MapEntry(k, v.clone())))),
        ));
        await t.pump();
        await t.pump();
        await expectLater(find.byType(RocketCollectShow), matchesGoldenFile('preview_ui/rocket_lv${level}_$i.png'));
      }
      debugDisableShadows = true;
    });
  }
}
