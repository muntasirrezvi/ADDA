// Renders the Golden Royal Carriage show at a few moments, the official badges and the new official frames.
@Tags(['preview'])
library;

import 'package:adda/widgets/badges.dart';
import 'package:adda/widgets/gift_fx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('royal preview', (t) async {
    t.view.physicalSize = const Size(1200, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Widget cell(double tt) => SizedBox(
          width: 300,
          height: 520,
          child: ColoredBox(color: const Color(0xFF1A0A2A), child: RoyalCarriage(t: tt, width: 300)),
        );
    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF101018),
          body: Column(children: [
            Row(children: [cell(.05), cell(.15), cell(.5), cell(.9)]),
            const SizedBox(height: 10),
            Row(children: [
              const SizedBox(width: 20),
              StaffBadge({'role': 'admin'}, height: 30),
              const SizedBox(width: 20),
              StaffBadge({'role': 'user', 'official': true}, height: 30),
              const SizedBox(width: 20),
              const Text('Riot', style: TextStyle(color: Colors.white, fontSize: 18)),
              const SizedBox(width: 30),
              for (final f in ['frame_super_admin', 'frame_official', 'frame_high_roller'])
                Padding(padding: const EdgeInsets.only(right: 16), child: SizedBox(width: 150, height: 150, child: Image.asset('assets/store/$f.webp'))),
            ]),
          ]),
        ),
      ));
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview/royal.png'));
  });
}
