// The Carrom table with sample data: full picture, inside a phone as the room's lower half, and while aiming.
//   flutter test --update-goldens test/carrom_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:adda/ui/carrom_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugDisableShadows;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

List<CarromPiece> _rack() {
  const r = .027;
  final out = <CarromPiece>[const CarromPiece(Offset(.5, .5), 'q')];
  Offset at(double d, double deg) => Offset(.5 + d * r * math.cos(deg * math.pi / 180), .5 + d * r * math.sin(deg * math.pi / 180));
  for (var k = 0; k < 6; k++) {
    out.add(CarromPiece(at(2.04, 16.0 + k * 60), k.isEven ? 'b' : 'w'));
  }
  for (var k = 0; k < 12; k++) {
    out.add(CarromPiece(at(k.isEven ? 4.08 : 3.56, 16.0 + k * 30), k.isEven ? 'w' : 'b'));
  }
  return out;
}

Widget _face(int i) => ClipOval(child: Image(image: FileImage(File('test/ui_fixtures/av$i.webp')), width: 130, height: 130, fit: BoxFit.cover));

void main() {
  for (final (name, size, height, scene, turn, tip) in [
    ('carrom_reference', const Size(402, 495), 495.0, CarromScene(pieces: _rack(), striker: const Offset(.5, .1575), glow: true), 1, 'Slide to move Striker'),
    ('carrom_room_half', const Size(390, 844), 480.0, CarromScene(pieces: _rack(), striker: const Offset(.5, .845), glow: true), 0, 'Slide to move Striker'),
    ('carrom_small_aiming', const Size(360, 640), 443.0, CarromScene(pieces: _rack(), striker: const Offset(.42, .845), glow: true, aimAng: -1.4, aimPow: .7), 0, null),
  ]) {
    testWidgets(name, timeout: const Timeout(Duration(minutes: 2)), (t) async {
      final l = FontLoader('Jost');
      for (final w in [400, 500, 600, 700, 800, 900]) {
        l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Jost-$w.ttf').readAsBytesSync())));
      }
      await l.load();
      debugDisableShadows = false;
      t.view.physicalSize = size * 3;
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final spin = AnimationController(vsync: t, duration: const Duration(seconds: 3))..value = .05;
      final view = CarromView(
        scene: ValueNotifier(scene),
        spin: spin,
        left: CarromSeat(face: _face(1), name: 'Mr Br...', coin: 'b', score: 0),
        right: CarromSeat(face: _face(2), name: 'xareef', coin: 'w', score: 0),
        turnSide: turn,
        turnFrom: .75,
        turnLeft: const Duration(seconds: 15),
        tip: tip,
        onSlide: (_) {},
        onMenu: () {},
      );
      // load the pictures first: an image first asked for by a widget never finishes in a test
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      await t.runAsync(() async {
        for (var i = 0; i < 3; i++) {
          await precacheImage(FileImage(File('test/ui_fixtures/av$i.webp')), t.element(find.byType(SizedBox).first));
        }
      });
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
        home: Material(color: const Color(0xFF1B1030), child: Align(alignment: Alignment.bottomCenter, child: SizedBox(width: size.width, height: height, child: view))),
      ));
      await t.pump();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$name.png'));
      debugDisableShadows = true;
      spin.dispose();
    });
  }
}
