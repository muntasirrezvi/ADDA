// Renders the redesigned Home (the real widgets, fixed sample data) at the prototype's phone size.
//   flutter test --update-goldens test/ui_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/ui/home_view.dart';
import 'package:adda/ui/nav.dart';
import 'package:adda/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugDisableShadows;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    if (File(f).existsSync()) l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

Face _face(int i) => (size) => ClipOval(child: Image(image: FileImage(File('test/ui_fixtures/av${i % 6}.webp')), width: size, height: size, fit: BoxFit.cover));

void main() {
  testWidgets('home', (t) async {
    await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
    await _font('Cinzel', [for (final w in [600, 700, 800]) 'assets/fonts/Cinzel-$w.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);

    // tests draw shadows as solid blocks unless told not to
    debugDisableShadows = false;
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      final ctx = t.element(find.byType(SizedBox).first);
      for (final n in ['bg', 'mic', 'gems', 'star', 'trophy', 'check', 'checkin', 'shieldfam', 'bag', 'diamond', 'rk-podium', 'rk-f1', 'rk-f2', 'rk-f3', 'i-home', 'i-play', 'i-game', 'i-msg', 'i-user', 'i-search', 'i-bell', 'i-plus']) {
        await precacheImage(AssetImage('assets/ui/$n.webp'), ctx);
      }
      for (var i = 0; i < 6; i++) {
        await precacheImage(FileImage(File('test/ui_fixtures/av$i.webp')), ctx);
      }
    });

    RoomTile room(int id, String name, String owner, String lang, String n, String tag, int f, {bool locked = false}) =>
        RoomTile(id: id, name: name, owner: owner, language: lang, count: n, tag: tag, locked: locked, face: _face(f), others: [_face(f + 1), _face(f + 2), _face(f + 3)]);

    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Jost', useMaterial3: true),
        home: Scaffold(
          extendBody: true,
          body: Stack(children: [
            Positioned.fill(
              child: HomeView(
                coins: '4M',
                unread: true,
                slides: const [
                  Slide(tag: 'RECHARGE EVENT', title: 'Recharge today, open free chests', button: 'Recharge now', colors: [Color(0xFF3A2208), Color(0xFF9B6B1F), Color(0xFFFFD98A)], shadow: U.gold, art: 'assets/ui/gems.webp'),
                  Slide(tag: 'NEW · PK BATTLE', title: 'Team up and win double gifts', button: 'Start a PK', colors: [Color(0xFF3A0F2A), Color(0xFFC2185B), Color(0xFFFF8A5C)], shadow: U.ruby, art: 'assets/ui/star.webp'),
                  Slide(tag: 'WEEKEND GALA · LIVE NOW', title: 'Top gifters win the Royal Carriage', button: 'Join the party', colors: [Color(0xFF2B1640), Color(0xFF5B2C86), Color(0xFFC48A3A)], shadow: Color(0xFF7C4DFF), art: 'assets/ui/mic.webp'),
                ],
                quick: const [
                  Quick('assets/ui/trophy.webp', 'Ranking', null),
                  Quick('assets/ui/check.webp', 'Tasks', null),
                  Quick('assets/ui/checkin.webp', 'Check-in', null),
                  Quick('assets/ui/shieldfam.webp', 'Family', null),
                  Quick('assets/ui/bag.webp', 'Store', null),
                ],
                stars: [Star('Nadia', '2.1M', _face(0)), Star('Aria', '1.4M', _face(2)), Star('Omar', '1.2M', _face(1))],
                live: [LiveFace('Nadia', _face(0), null), LiveFace('Omar', _face(1), null), LiveFace('Aria', _face(2), null), LiveFace('Sameer', _face(3), null)],
                tabs: const ['Popular', 'New', 'Following', 'Bangla', 'Arabic', 'Music'],
                tab: 0,
                onTab: (_) {},
                emptyText: '',
                rooms: [
                  room(0, 'Midnight Adda', 'Nadia', 'Bangla', '1.2K', 'Music', 0),
                  room(1, 'Dubai Majlis', 'Omar', 'Arabic', '860', 'Chat', 1),
                  room(2, 'Lofi & Chill', 'Aria', 'English', '412', 'Music', 2),
                  room(3, 'Shayari Raat', 'Sameer', 'Hindi', '298', 'Poetry', 3, locked: true),
                  room(4, 'K-Pop Party', 'Layla', 'English', '1.9K', 'Party', 4),
                  room(5, 'Study With Me', 'Kenji', 'English', '640', 'Study', 5),
                ],
              ),
            ),
            Positioned(right: 18, bottom: 104, child: GoLiveButton(onTap: () {})),
          ]),
          bottomNavigationBar: AddaNav(index: 0, onTap: (_) {}),
        ),
      ));
    });

    Future<void> shot(String name) async {
      await t.pump(const Duration(milliseconds: 100));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$name.png'));
    }

    await shot('home_top');
    final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(780);
    await t.pump(const Duration(milliseconds: 100));
    await shot('home_rooms');

    // a small phone must not overflow
    t.view.physicalSize = const Size(960, 1920);
    scroll.position.jumpTo(0);
    await t.pump(const Duration(milliseconds: 100));
    await shot('home_small');
    await t.pumpWidget(const SizedBox());
    debugDisableShadows = true;
  }, timeout: const Timeout(Duration(minutes: 3)));
}
