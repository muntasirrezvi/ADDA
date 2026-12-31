// The cover photo: on a profile (alone and with a CP), on "My profile" and the framing screen.
//   flutter test --update-goldens test/cover_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:adda/ui/couple.dart';
import 'package:adda/ui/cover.dart';
import 'package:adda/ui/me_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the crop always fills the frame and stays inside the picture', () {
    for (final size in const [Size(1000, 1000), Size(3000, 600)]) {
      for (final zoom in [1.0, 2.5, 4.0]) {
        final r = coverCrop(size, zoom, const Offset(-500, 9000));
        expect(r.width / r.height, closeTo(coverAspect, 0.001));
        expect(r.left, greaterThanOrEqualTo(-0.001));
        expect(r.top, greaterThanOrEqualTo(-0.001));
        expect(r.right, lessThanOrEqualTo(size.width + 0.001));
        expect(r.bottom, lessThanOrEqualTo(size.height + 0.001));
      }
    }
  });

  testWidgets('cover', (t) async {
    final font = FontLoader('Jost')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Jost-700.ttf').readAsBytesSync())));
    await font.load();
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final photo = File('assets/themes/royal_hall.webp').readAsBytesSync();
    const pictures = ['assets/themes/moon_lake.webp', 'assets/ui/cp-ring.webp', 'assets/ui/x-cphearts.webp'];
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      for (final a in pictures) {
        await precacheImage(AssetImage(a), t.element(find.byType(SizedBox))).timeout(const Duration(seconds: 10), onTimeout: () {});
      }
      // a cut-out cover keeps the Facebook cover shape
      final codec = await ui.instantiateImageCodec(photo);
      final image = (await codec.getNextFrame()).image;
      final png = await renderCover(image, coverCrop(Size(image.width.toDouble(), image.height.toDouble()), 1, Offset.zero));
      final out = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
      expect(out.width / out.height, closeTo(coverAspect, 0.02));
    });

    Widget cover() => Image.asset('assets/themes/moon_lake.webp', fit: BoxFit.cover);
    Widget face(Color ring) => Container(width: 100, height: 100, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFCAA47A), border: Border.all(color: ring, width: 3)));
    const head = Row(children: [CircleAvatar(backgroundColor: Color(0x99000000)), Spacer(), CircleAvatar(backgroundColor: Color(0x99000000))]);

    Future<void> shot(String file, Size size, Widget page) async {
      t.view.physicalSize = size * 3;
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Jost', brightness: Brightness.dark),
        home: page,
      ));
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        await t.pump(const Duration(milliseconds: 250));
      }
      expect(t.takeException(), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$file.png'));
    }

    await shot(
      'cover_profiles',
      const Size(360, 460),
      Scaffold(
        backgroundColor: const Color(0xFF141016),
        body: Column(children: [
          CoverTop(cover: cover(), head: head, hero: face(const Color(0xFFE8C47C)), heroHeight: 132),
          const SizedBox(height: 16),
          CoverTop(cover: cover(), head: head, hero: CoupleHeader(owner: face(const Color(0xFFE8C47C)), partner: face(const Color(0xFFFF7AAE))), heroHeight: 140),
        ]),
      ),
    );
    await shot(
      'cover_me',
      const Size(320, 420),
      Scaffold(
        backgroundColor: const Color(0xFF160B2B),
        body: SingleChildScrollView(child: MeHero(avatar: face(const Color(0xFFE8C47C)), level: 12, name: 'MON', pills: const [], badges: const [], cover: cover(), onEdit: () {})),
      ),
    );
    await shot(
      'me_couple',
      const Size(320, 420),
      Scaffold(
        backgroundColor: const Color(0xFF160B2B),
        body: SingleChildScrollView(
          child: MeHero(avatar: face(const Color(0xFFE8C47C)), level: 12, name: 'MON', gender: 'female', pills: const [], badges: const [], cover: cover(), couple: CoupleHeader(owner: face(const Color(0xFFE8C47C)), partner: face(const Color(0xFFFF7AAE))), below: const CpBanner(level: 3, name: 'alvi', days: 24)),
        ),
      ),
    );
    await shot('cover_edit', const Size(360, 700), CoverScreen(initial: photo, pick: () async => null, onSave: (_) async => true, onRemove: () async => true));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
