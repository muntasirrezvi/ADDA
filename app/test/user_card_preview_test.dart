// The room's half-screen user card, as a host sees it and as anyone else does.
//   flutter test --update-goldens test/user_card_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/ui/user_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('user_card', (t) async {
    final font = FontLoader('Jost')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Jost-700.ttf').readAsBytesSync())));
    await font.load();
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    for (final (file, size, host) in [('user_card_host', const Size(360, 740), true), ('user_card_guest', const Size(320, 640), false)]) {
      t.view.physicalSize = size * 3;
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
        home: Scaffold(
          backgroundColor: const Color(0xFF3A2614),
          body: Align(
            alignment: Alignment.bottomCenter,
            child: UserCard(
              key: ValueKey(file),
              photo: const CircleAvatar(radius: 36, backgroundColor: Color(0xFFCAA47A)),
              name: const Text('A rather long user name here', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 19, color: Colors.white)),
              gender: host ? 'male' : 'female',
              idText: 'ID 214',
              badges: const [],
              wealth: 'Lv.9',
              popular: '2.1M',
              vip: 'Lv.8',
              info: () async => (followers: 25, following: false, rank: host ? 3 : null),
              onFollow: (_) async => true,
              onSend: () {},
              top: [CardAction('menu', 'Profile', () {}), CardAction('at', 'Mention', () {}), CardAction('chat', 'Message', () {})],
              actions: host
                  ? [CardAction('role', 'Set admin', () {}), CardAction('ban', 'Ban user', () {}, danger: true), CardAction('micoff', 'Mute user', () {}), CardAction('leave', 'Leave the seat', () {}), CardAction('mute', 'Mute for me', () {})]
                  : [CardAction('mute', 'Mute for me', () {}), CardAction('entrance', 'Same entrance', () {})],
            ),
          ),
        ),
      ));
      for (final e in find.byType(Image).evaluate()) {
        await t.runAsync(() => precacheImage((e.widget as Image).image, e));
      }
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$file.png'));
    }
  });
}
