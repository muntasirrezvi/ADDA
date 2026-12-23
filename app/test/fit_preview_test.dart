// Every device size maps onto a drawing area the screens are built for,
// and the screens that need no server are laid out on each device without overflow.
@Tags(['preview'])
library;

import 'package:adda/screens/day.dart';
import 'package:adda/screens/meme.dart';
import 'package:adda/theme.dart';
import 'package:adda/ui/fit.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const devices = <String, Size>{
  'tiny': Size(320, 568),
  'small': Size(360, 640),
  'normal': Size(393, 852),
  'large': Size(430, 932),
  'long': Size(360, 800),
  'fold': Size(673, 841),
  'tablet': Size(800, 1280),
  'tablet_wide': Size(1280, 800),
  'sideways': Size(844, 390),
};

void main() {
  // the real app font, so text is as wide as on a phone
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = FontLoader('Jost');
    for (final w in [400, 500, 600, 700, 800]) {
      font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Jost-$w.ttf').readAsBytesSync())));
    }
    await font.load();
  });

  test('every device gets a drawing area that fits', () {
    for (final d in devices.entries) {
      final f = FitSpec.of(d.value);
      expect(f.width * f.scale, lessThanOrEqualTo(d.value.width + .5), reason: d.key);
      expect(f.height * f.scale, closeTo(d.value.height, .5), reason: d.key);
      if (d.key != 'sideways') {
        expect(f.width, greaterThanOrEqualTo(389.5), reason: d.key);
        expect(f.height, greaterThanOrEqualTo(699.5), reason: d.key);
      }
    }
  });

  for (final d in devices.entries) {
    testWidgets('day writer on ${d.key}', (t) async {
      t.view.physicalSize = d.value;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(theme: buildTheme(), builder: (_, c) => FitScreen(child: c!), home: const DayComposer(kind: 'txt')));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });
  }

  for (final d in devices.entries) {
    testWidgets('meme maker on ${d.key}', (t) async {
      t.view.physicalSize = d.value;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(theme: buildTheme(), builder: (_, c) => FitScreen(child: c!), home: const MemeScreen()));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });
  }
}
