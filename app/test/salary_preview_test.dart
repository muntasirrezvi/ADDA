// My salary: a BD's week and month and a moderator, drawn with sample data.
//   flutter test --update-goldens test/salary_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/ui/salary_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _bd = <String, dynamic>{
  'role': 'bd',
  'code': 10042,
  'bd_cut_pct': 5,
  'bd_month_min': 200000,
  'bd_month_pct': 3,
  'weeks': [
    {'period': '2026-12-27', 'sales': 25000, 'base': 23750, 'rate': 8, 'amount': 1900, 'next': {'sales': 50000, 'rate': 10}, 'paid': null},
    {'period': '2026-12-20', 'sales': 60000, 'base': 57000, 'rate': 10, 'amount': 5700, 'paid': {'amount': 5700, 'ref': '9AB7C2K1XY'}},
    {'period': '2026-12-13', 'sales': 8000, 'base': 7600, 'rate': 5, 'amount': 380, 'paid': null},
  ],
  'months': [
    {'period': '2027-01-01', 'sales': 25000, 'base': 23750, 'rate': 0, 'amount': 0, 'target': 200000, 'paid': null},
    {'period': '2026-12-01', 'sales': 220000, 'base': 209000, 'rate': 3, 'amount': 6270, 'paid': null},
  ],
};

const _mod = <String, dynamic>{
  'role': 'moderator',
  'code': 10001,
  'weeks': [],
  'months': [
    {'period': '2027-01-01', 'sales': 123456789, 'base': 92592591, 'rate': 6.5, 'bonus_rate': 2.5, 'count': 5, 'amount': 6018518, 'next': {'sales': 1500000000, 'count': 10, 'bonus': 3}, 'paid': null},
  ],
};

void main() {
  test('taka in lakh style, never rounded up', () {
    expect(salaryTk(999), '৳999');
    expect(salaryTk(23750), '৳23,750');
    expect(salaryTk(1000000.9), '৳10,00,000');
  });

  testWidgets('my salary', (t) async {
    for (final w in [500, 700, 800]) {
      final f = File('assets/fonts/Jost-$w.ttf');
      final font = FontLoader('Jost')..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await font.load();
    }
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    for (final (name, size) in [('small', const Size(320, 640)), ('tall', const Size(390, 860))]) {
      t.view.physicalSize = size * 2;
      for (final (shot, data, tab) in [('bd_week', _bd, 0), ('bd_month', _bd, 1), ('mod', _mod, 0)]) {
        await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
          home: SalaryView(data: data, tab: tab, onTab: (_) {}),
        ));
        await t.runAsync(() async {
          await precacheImage(const AssetImage('assets/ui/x-cash.webp'), t.element(find.byType(SalaryView))).timeout(const Duration(seconds: 10), onTimeout: () {});
        });
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/salary_${name}_$shot.png'));
      }
    }
  });
}
