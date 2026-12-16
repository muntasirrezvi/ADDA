// Renders room seats wearing every frame (and one without) at real seat size, to check by eye that each
// frame covers the seat, all frames are equally big and the photo fills each frame's hole.
@Tags(['preview'])
library;

import 'package:adda/screens/room_screen.dart' show SpeakingSeat;
import 'package:adda/widgets/frame_fx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _frames = ['frame_amethyst', 'frame_angel', 'frame_bd', 'frame_diamond', 'frame_diamond_wings', 'frame_fire', 'frame_galaxy', 'frame_high_roller', 'frame_ice', 'frame_laurel', 'frame_moderator', 'frame_newbie', 'frame_official', 'frame_peacock', 'frame_rose', 'frame_rosequeen', 'frame_royal', 'frame_sakura', 'frame_seraph', 'frame_serpent', 'frame_stardust', 'frame_super_admin', 'frame_superintendent', 'pframe_amethyst_crown', 'pframe_celestial', 'pframe_dragon', 'pframe_gold_flame', 'pframe_imperial', 'pframe_inferno'];

void main() {
  testWidgets('seat frames preview', (t) async {
    t.view.physicalSize = const Size(1500, 1400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    Widget seat(String? frame, {bool speaking = false}) {
      const size = 58.0;
      final p = <String, dynamic>{'username': frame == null ? 'Plain' : frame.replaceAll('frame_', '').replaceAll('pframe_', '')};
      final framed = frame != null;
      final photo = framed ? (size + 24) / frameScaleFor(frame) : size + 6;
      // the same drawing as Avatar(): photo (a flat pink disc, so any gap shows) under the measured frame
      Widget disc(double d) => Container(width: d, height: d, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFF4FA0)));
      final fit = framed ? frameFit(frame, photo) : null;
      final avatar = fit == null
          ? disc(photo)
          : SizedBox(
              width: photo,
              height: photo,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(child: Center(child: disc(fit.photo))),
                Positioned(left: fit.left, top: fit.top, width: fit.width, height: fit.height, child: Image.asset('assets/store/$frame.webp', fit: BoxFit.contain)),
              ]),
            );
      return SizedBox(
        width: 98,
        height: 112,
        child: Column(children: [
          SpeakingSeat(speaking: speaking, size: size, framed: framed, outer: framed ? size + 24 : size + 14, child: avatar),
          Text(p['username'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 9)),
        ]),
      );
    }

    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF1B2A3A),
          body: Wrap(children: [seat(null), seat(null, speaking: true), for (final f in _frames) seat(f), seat('frame_official', speaking: true)]),
        ),
      ));
      for (final e in find.byType(Image).evaluate()) {
        final img = (e.widget as Image).image;
        if (img is AssetImage || img is ExactAssetImage) await precacheImage(img, e);
      }
    });
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview/seats.png'));
  });
}
