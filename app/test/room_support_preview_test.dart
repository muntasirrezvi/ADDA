// Room Support: the button and the three tabs, drawn with sample data.
//   flutter test --update-goldens test/room_support_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/ui/room_support_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _rows = [
  [20, 13500000, 1270000, 340000, 1], [50, 27000000, 2740000, 500000, 2], [75, 57000000, 6590000, 820000, 3],
  [100, 87000000, 10130000, 1270000, 3], [150, 150000000, 18050000, 1750000, 4], [200, 225000000, 27210000, 2710000, 4],
  [300, 315000000, 38930000, 3280000, 5], [350, 447000000, 56300000, 4050000, 5], [400, 597000000, 76620000, 4570000, 6],
  [450, 700000000, 90150000, 5750000, 6], [500, 800000000, 104330000, 6070000, 6], [550, 900000000, 118850000, 6260000, 7],
  [600, 1000000000, 133700000, 6300000, 7], [650, 1100000000, 148900000, 6200000, 8], [700, 1200000000, 164440000, 5960000, 8],
];

void main() {
  test('coins are never rounded up', () {
    expect(supportCoins(2740000), '2.74M');
    expect(supportCoins(1200000000), '1,200M');
    expect(supportCoins(273333), '273.33K');
    expect(supportCoins(13499999), '13.49M');
    expect(supportCoins(133700000), '133.7M');
    expect(supportCoins(56300000), '56.3M');
  });

  testWidgets('room support', (t) async {
    for (final w in [500, 700, 800]) {
      final f = File('assets/fonts/Jost-$w.ttf');
      final font = FontLoader('Jost')..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await font.load();
    }
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final now = DateTime(2027, 1, 4, 13);
    final data = <String, dynamic>{
      'levels': [for (final r in _rows) {'users': r[0], 'coins': r[1], 'owner': r[2], 'partner': r[3], 'n': r[4]}],
      'users': 62, 'coins': 41000000, 'level': 2, 'role': 'owner', 'picked': false, 'can_pick': true,
      'ends_at': '2027-01-09T12:00:00',
      'last': {'level': 2, 'owner': 2740000, 'partner': 500000, 'n': 2, 'each': 250000, 'settled': false},
      'candidates': [
        {'user_id': 'a', 'username': 'alvi', 'public_id': 10001},
        {'user_id': 'b', 'username': 'Rafi', 'public_id': 10042},
        {'user_id': 'c', 'username': 'Sara with a very long name indeed', 'public_id': 10107},
      ],
      'partners': const [],
    };
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      for (final a in ['rs-hero', 'rs-people', 'rs-coins', 'rs-shake', 'rs-chest', 'x-calendar', 'rw-chest', 'em-trophycup', 'rs-bronze', 'rs-silver', 'rs-gold', 'rs-diamond', 'x-coin', 'ld-lock', 'ld-ok']) {
        await precacheImage(AssetImage('assets/ui/$a.webp'), t.element(find.byType(SizedBox))).timeout(const Duration(seconds: 10), onTimeout: () {});
      }
    });

    // a small phone and a tall one: nothing may overflow
    for (final (name, size) in [('small', const Size(320, 640)), ('tall', const Size(390, 860))]) {
      t.view.physicalSize = size * 2;
      for (var tab = 0; tab < 3; tab++) {
        await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
          home: RoomSupportView(data: data, tab: tab, onTab: (_) {}, onBack: () {}, now: now, selected: const {'a', 'b'}),
        ));
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/support_${name}_$tab.png'));
      }
    }
    t.view.physicalSize = const Size(100, 120) * 2;
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: Center(child: SupportButtonFace(data: data))));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/support_button.png'));
  });

    // the room banner: turns by itself, by swipe, and opens what is showing
    final opened = <String>[];
    RoomEvent ev(String art, String title) => RoomEvent(art, title, 'Every day', const [Color(0xF20F6B55), Color(0xF224124A)], () => opened.add(title));
    t.view.physicalSize = const Size(110, 140) * 2;
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
      home: Material(
        color: const Color(0xFF14101C),
        child: Center(
          child: RoomEventBanner(
            support: data,
            onSupport: () => opened.add('support'),
            events: [ev('x-calendar', 'Daily Tasks'), ev('rw-chest', 'Recharge'), ev('em-trophycup', 'Weekend Gala')],
          ),
        ),
      ),
    ));
    final banner = find.byType(RoomEventBanner);
    final body = find.descendant(of: banner, matching: find.byType(AnimatedSwitcher));
    for (var k = 0; k < 4; k++) {
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/room_banner_$k.png'));
      await t.tap(body);
      await t.pump(const Duration(seconds: 4));
    }
    await t.pumpAndSettle();
    expect(opened, ['support', 'Daily Tasks', 'Recharge', 'Weekend Gala']);
    await t.fling(body, const Offset(-50, 0), 600);
    await t.pumpAndSettle();
    await t.tap(body);
    expect(opened.last, 'Daily Tasks');
    await t.fling(body, const Offset(50, 0), 600);
    await t.pumpAndSettle();
    await t.tap(body);
    expect(opened.last, 'support');
    await t.pumpWidget(const SizedBox());
  });
}
