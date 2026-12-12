// Renders the Greedy screen (bet time and the result popup) to PNGs with fixed data and real fonts,
// so its look can be checked against the design without a phone.
//   flutter test --update-goldens --tags preview test/greedy_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/screens/greedy_invoice.dart';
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
          'round': now ~/ 35000,
          'now_ms': now,
          'bet_until_ms': phase == 'bet' ? now + 12400 : now - 1000,
          'ends_ms': now + 6000,
          'players': 23,
          'all_bets': <String, dynamic>{},
          'my_bets': {'apple': 10000, 'pizza': 50000},
          if (phase == 'bet') '_staged': {'chicken': 10000, 'mango': 5000, 'g_pizza': 1000},
          '_today': {'rounds': 12, 'bet': 1250000, 'win': 1690000, 'wins': 5},
          'history': ['apple', 'fish', 'lemon', 'strawberry', 'mango', 'burger', 'apple', 'pizza', 'lemon'],
          'chests': {'bet': 60000000, 'win': 450000, 'levels': [5000000, 50000000, 250000000, 500000000, 2500000000], 'opened': [1]},
          if (phase == 'show') 'result': 'apple',
          if (phase == 'show') 'me': {'bet': 60000, 'win': 50000},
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
    // the daily invoice
    final day = DateTime.now().toUtc().add(const Duration(hours: 6));
    final dayStr = '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final invoice = <String, dynamic>{
      'day': dayStr,
      'summary': {'rounds': 3, 'bet': 135000, 'win': 337900, 'wins': 2},
      'groups': {'g_fruit': 1.25, 'g_pizza': 4.3},
      'rounds': [
        {'round_no': 1383, 'at_ms': now - 60000, 'settled': true, 'result': 'pizza', 'mult': 25, 'group': 'g_pizza',
         'bets': {'apple': 1000, 'lemon': 1000, 'strawberry': 2000, 'mango': 1000, 'fish': 1000, 'pizza': 5000, 'g_pizza': 3000}, 'bet': 14000, 'win': 137900},
        {'round_no': 1381, 'at_ms': now - 140000, 'settled': true, 'result': 'apple', 'mult': 5, 'group': 'g_fruit',
         'bets': {'apple': 40000, 'chicken': 10000}, 'bet': 50000, 'win': 200000},
        {'round_no': 1377, 'at_ms': now - 300000, 'settled': true, 'result': 'burger', 'mult': 15, 'group': 'g_pizza',
         'bets': {'mango': 50000, 'lemon': 21000}, 'bet': 71000, 'win': 0},
      ],
    };
    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: GreedyInvoiceScreen(preview: (days: [
          {'day': dayStr, 'rounds': 3, 'bet': 135000, 'win': 337900},
          {'day': '2026-12-11', 'rounds': 41, 'bet': 4100000, 'win': 3900000},
        ], invoice: invoice)),
      ));
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pump(const Duration(milliseconds: 600));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview/greedy_invoice.png'));
    await t.pumpWidget(const SizedBox());
  });
}
