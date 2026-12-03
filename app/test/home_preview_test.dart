// Renders the top of the home screen (banners, event cards, rankings) to a PNG, with fixed data and
// real fonts, so a redesign can be checked without an emulator.
//   flutter test --update-goldens --tags preview test/home_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/screens/events_screen.dart';
import 'package:adda/screens/home_screen.dart';
import 'package:adda/screens/leaderboard_screen.dart';
import 'package:adda/theme.dart';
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
  testWidgets('home preview', (t) async {
    final dir = Platform.environment['PREVIEW_FONTS'] ?? 'test/fonts';
    await _font('Jakarta', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) '$dir/PlusJakartaSans-$w.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);

    t.view.physicalSize = const Size(1080, 1900);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    final banners = [
      {'title': 'Invite friends', 'subtitle': 'Earn 200K coins for every friend', 'cta_label': 'Invite', 'action': 'invite', 'color_from': '#2a9d7f', 'color_to': '#0b3328'},
      {'title': 'First top-up: double coins', 'subtitle': 'Your first recharge gets 100% bonus', 'cta_label': 'Top up', 'action': 'topup:first', 'color_from': '#d8b77a', 'color_to': '#5a3d12'},
      {'title': 'Weekly Gift King', 'subtitle': 'Top gifters win a golden frame', 'cta_label': 'See ranking', 'action': 'leaderboard', 'color_from': '#c9506c', 'color_to': '#3d0c1c'},
    ];
    final events = <Map>[
      {'title': 'Lucky Wheel 🎡', 'sub': 'Do daily tasks, earn points, spin for coins', 'action': 'wheel', 'colors': ['#2A3FD6', '#7B2FF0']},
      {'title': 'Family Ranking 🛡', 'sub': 'Team up and climb the weekly family ranking', 'action': 'family', 'colors': ['#243B8F', '#5A1F8F']},
      {'title': 'VIP & SVIP 👑', 'sub': 'Buy coins to level up your VIP and unlock SVIP', 'action': 'vip', 'colors': ['#5A3A10', '#C08A2E']},
    ];
    Map<String, dynamic> p(String n) => {'username': n, 'avatar_url': null, 'avatar_preset': 1};
    final rank = [
      [p('Rezvi'), p('Alvi'), p('Ayman')],
      [p('Nadia'), p('Rdx'), p('Towhid')],
    ];
    final theme = ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: C.bg, fontFamily: 'Jakarta', useMaterial3: true);

    for (final v in [0, 1, 2]) {
      final order = [...banners.skip(v), ...banners.take(v)];
      final ev = [...events.skip(v), ...events.take(v)];
    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(
          body: SafeArea(
            child: Column(children: [
              const SizedBox(height: 8),
              HomeBanners(key: ValueKey('b$v'), banners: order, onTap: (_) {}),
              EventCarousel(key: ValueKey('e$v'), preview: ev),
              LeaderboardStrip(preview: rank),
              const SizedBox(height: 12),
            ]),
          ),
        ),
      ));
      // decode the pictures
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview/home_top_$v.png'));
    await t.pumpWidget(const SizedBox());
    }
  });
}
