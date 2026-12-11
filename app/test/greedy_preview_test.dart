// Renders the Greedy screen (bet time and the result popup) to PNGs with fixed data and real fonts,
// so its look can be checked against the design without a phone.
//   flutter test --update-goldens --tags preview test/greedy_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/screens/greedy_live.dart';
import 'package:adda/services/api.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    if (File(f).existsSync()) l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

void main() {
  testWidgets('greedy preview', (t) async {
    final dir = Platform.environment['PREVIEW_FONTS'] ?? 'test/fonts';
    await _font('Jakarta', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) '$dir/PlusJakartaSans-$w.ttf']);
    await _font('Lilita', ['$dir/LilitaOne-Regular.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    greedyFontOverride = 'Lilita';
    App.i.coins.value = 1081429836300563;

    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    final theme = ThemeData(brightness: Brightness.dark, fontFamily: 'Jakarta', useMaterial3: true);
    final now = DateTime.now().millisecondsSinceEpoch;
    Map<String, dynamic> state(String phase) => {
          'phase': phase,
          'round': 1,
          'now_ms': now,
          'bet_until_ms': phase == 'bet' ? now + 12400 : now - 1000,
          'ends_ms': now + 6000,
          'players': 23,
          'all_bets': {'apple': 1140000, 'lemon': 1130000, 'strawberry': 111000, 'mango': 104000, 'fish': 152000, 'burger': 2010000, 'pizza': 561000, 'chicken': 12000},
          'my_bets': {'apple': 10000, 'chicken': 10000, 'lemon': 10000, 'pizza': 10000},
          'history': ['apple', 'fish', 'lemon', 'strawberry', 'mango', 'burger', 'apple', 'pizza', 'lemon'],
          'chests': {'bet': 60000000, 'win': 450000, 'levels': [5000000, 50000000, 250000000, 500000000, 2500000000], 'opened': [1]},
          if (phase == 'show') 'result': 'apple',
          if (phase == 'show') 'me': {'win': 50000},
          if (phase == 'show') 'top': [
            {'username': 'Layla', 'win': 260000},
            {'username': 'Sakib', 'win': 250000},
          ],
          if (phase == 'show') '_popup': true,
          if (phase == 'show') '_light': 0,
        };

    for (final phase in ['bet', 'show']) {
      await t.runAsync(() async {
        await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: theme, home: GreedyLive(key: ValueKey(phase), preview: state(phase))));
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview/greedy_$phase.png'));
    }
    await t.pumpWidget(const SizedBox());
  });
}
