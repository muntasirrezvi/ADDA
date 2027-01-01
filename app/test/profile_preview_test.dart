// The profile design on many screens: nothing may overflow, and a picture of each is saved.
//   flutter test --update-goldens test/profile_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/ui/couple.dart';
import 'package:adda/ui/profile_kit.dart';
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

Widget _page({required bool couple, required bool cover, required bool blocked, required String name, required bool docked}) {
  Widget face(Color ring, double s) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFCAA47A), border: Border.all(color: ring, width: 3)));
  Widget gold([double h = 52, double size = 18]) => ProfileGoldButton(label: 'Follow', icon: Icons.add_rounded, onTap: () {}, height: h, size: size);
  final actions = [
    VipAction(Icons.chat_bubble_rounded, 'Message', OrbColor.blue, () {}),
    VipAction(Icons.call_rounded, 'Call', OrbColor.green, () {}),
    VipAction(Icons.videocam_rounded, 'Video', OrbColor.violet, () {}),
    VipAction(Icons.card_giftcard_rounded, 'Gift', OrbColor.pink, () {}),
  ];
  return Scaffold(
    backgroundColor: const Color(0xFF120B1E),
    body: Stack(children: [
      SingleChildScrollView(
        child: Fit390(
          child: Column(children: [
            ProfileCover(
              cover: cover ? Image.asset('assets/themes/moon_lake.webp', fit: BoxFit.cover) : null,
              head: const Row(children: [CircleAvatar(backgroundColor: Color(0x99000000)), Spacer(), CircleAvatar(backgroundColor: Color(0x99000000))]),
              name: ProfileName(name, verified: true),
            ),
            ProfileInfo(
              avatar: face(const Color(0xFFE8C47C), 82),
              couple: couple ? CoupleHeader(owner: face(const Color(0xFFE8C47C), 100), partner: face(const Color(0xFFFF7AAE), 100)) : null,
              pills: const [
                ProfilePill('Lv100', icon: 'assets/ui/lv-wing.webp', colors: [Color(0xFFB06AF0), Color(0xFF5A8AF0)]),
                ProfilePill('SVIP10', icon: 'assets/levels/svip10.webp', colors: [Color(0xFFC81E78), Color(0xFFF08A3C)]),
                ProfilePill('Adda Plus', icon: 'assets/ui/pl-badge.webp', colors: [Color(0xFF0C2C50), Color(0xFF2A8AC0)]),
              ],
              idPill: const ProfilePill('United Arab Emirates', lead: 'ID 10000001'),
              meta: [Image.asset('assets/ui/uc-male.webp', width: 24, height: 24), const Text('Last seen 8 h ago', style: TextStyle(fontSize: 12))],
            ),
            if (couple) const Padding(padding: EdgeInsets.only(top: 10), child: CpBanner(level: 3, name: 'A very long partner name here', days: 2400)),
            VipCard(
              stats: const [
                VipStat('assets/ui/rs-people.webp', '12.4M', 'Fans'),
                VipStat('assets/ui/rw-follow.webp', '999.9K', 'Following'),
                VipStat('assets/ui/x-handshake.webp', '2', 'Friends'),
                VipStat('assets/ui/fl-diamond.webp', '279.9T', 'Charm', gold: true),
              ],
              button: gold(),
              actions: actions,
              note: blocked ? 'You blocked this person.' : null,
            ),
            MedalStage([Medal.honor('top_charm', 3)!, Medal.honor('top_gamer', 2)!, Medal.honor('top_gifter', 2)!, Medal.honor('top_winner', 2)!, Medal.family('KING')]),
            const SizedBox(height: 400),
          ]),
        ),
      ),
      if (docked) Positioned(left: 0, right: 0, bottom: 0, child: VipDock(show: true, button: gold(44, 15), actions: actions)),
    ]),
  );
}

void main() {
  testWidgets('profile on every screen size', (t) async {
    await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    debugDisableShadows = false;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      final ctx = t.element(find.byType(SizedBox).first);
      for (final a in [
        'themes/moon_lake', 'ui/lv-wing', 'levels/svip10', 'ui/pl-badge', 'ui/uc-male', 'ui/rs-people', 'ui/rw-follow', 'ui/x-handshake', 'ui/fl-diamond',
        'ui/cp-ring', 'ui/x-cphearts', 'ui/md-charm', 'ui/md-gamer', 'ui/md-gifter', 'ui/md-winner', 'ui/md-family', 'ui/md-back',
      ]) {
        await precacheImage(AssetImage('assets/$a.webp'), ctx, onError: (_, __) {}).timeout(const Duration(seconds: 10), onTimeout: () {});
      }
    });

    Future<void> shot(String file, Size size, {bool couple = false, bool cover = true, bool blocked = false, bool docked = false, String name = '⋆.˚RDX˚.⋆', double text = 1}) async {
      t.view.physicalSize = size * 2;
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
        home: _page(couple: couple, cover: cover, blocked: blocked, name: name, docked: docked),
      ));
      for (var i = 0; i < 4; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(t.takeException(), isNull, reason: file);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$file.png'));
    }

    await shot('profile_390', const Size(390, 844));
    await shot('profile_280', const Size(280, 653), text: 1.6, name: 'A very very long user name that must shrink');
    await shot('profile_320', const Size(320, 568), blocked: true, cover: false);
    await shot('profile_360_cp', const Size(360, 740), couple: true);
    await shot('profile_430', const Size(430, 932), docked: true);
    await shot('profile_tablet', const Size(820, 1180), couple: true, docked: true);
    await shot('profile_land', const Size(844, 390), text: 1.3);

    // the buttons and medals answer
    var taps = 0;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Fit390(child: Column(children: [
      VipCard(stats: const [VipStat('assets/ui/rs-people.webp', '1', 'Fans')], button: ProfileGoldButton(label: 'Follow', icon: Icons.add, onTap: () => taps++), actions: [VipAction(Icons.call, 'Call', OrbColor.green, () => taps++)]),
      MedalStage([Medal.honor('top_charm', 3)!, Medal.honor('top_gamer', 2)!, Medal.family('KING')]),
    ]))))));
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Follow'));
    await t.tap(find.text('Call'));
    expect(taps, 2);
    expect(find.text('#3 Charm'), findsOneWidget);
    await t.ensureVisible(find.byType(MedalStage));
    await t.pump();
    await t.drag(find.byType(MedalStage), const Offset(-150, 0));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('#3 Charm'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    debugDisableShadows = true;
  });
}
