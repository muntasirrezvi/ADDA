// CP couples side by side: the heart between their seats (and none across two rows).
//   flutter test --update-goldens test/cp_hearts_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/screens/room_screen.dart' show SpeakingSeat;
import 'package:adda/ui/room_view.dart';
import 'package:adda/widgets/cp_hearts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('cp_hearts', (t) async {
    final font = FontLoader('Jost')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Jost-700.ttf').readAsBytesSync())));
    await font.load();
    t.view.physicalSize = const Size(360, 260) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final keys = {for (var i = 1; i <= 10; i++) i: GlobalKey()};
    const size = 42.8; // five across on a 360 wide phone
    Widget seat(int i) => SizedBox(
          width: 68.8,
          child: SeatTile(
            photo: SpeakingSeat(key: keys[i], speaking: false, size: size, child: const CircleAvatar(radius: size / 2, backgroundColor: Color(0xFF5B3A8C))),
            name: Text('No.$i', style: const TextStyle(fontFamily: 'Jost', fontSize: 11, color: Colors.white)),
          ),
        );
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF140C24),
        body: CpHearts(
          seated: {for (var i = 1; i <= 10; i++) i: 'u$i'},
          seatKeys: keys,
          // 2+3 sit together, 5+6 are on two rows (no heart), 8+9 sit together
          pairs: const [('u2', 'u3'), ('u5', 'u6'), ('u8', 'u9')],
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              for (final row in const [[1, 2, 3, 4, 5], [6, 7, 8, 9, 10]])
                Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [for (final i in row) seat(i)])),
            ]),
          ),
        ),
      ),
    ));
    await t.runAsync(() async {
      await precacheImage(const AssetImage('assets/ui/x-cpheart3d.webp'), t.element(find.byType(CpHearts)));
    });
    await t.pump();
    await t.pump();
    expect(find.byType(Image), findsNWidgets(2));
    await t.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(Scaffold), matchesGoldenFile('preview_ui/cp_hearts.png'));
  });
}
