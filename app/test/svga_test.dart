import 'dart:io';

import 'package:adda/widgets/svga_player.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads an SVGA 2.x file', () {
    final d = SvgaData.parse(File('test/crown_shower.svga').readAsBytesSync());
    expect(d.width, 750);
    expect(d.height, 1334);
    expect(d.fps, 20);
    expect(d.frames, 80);
    expect(d.images.keys, containsAll(['glow', 'spark', 'crown', 'coin', 'snd']));
    expect(d.sprites.length, 32);
    expect(d.sprites.every((s) => s.frames.length == 80), isTrue);
    expect(d.audios.single.key, 'snd');
    expect(d.duration, const Duration(seconds: 4));
  });

  test('refuses junk instead of crashing', () {
    expect(() => SvgaData.parse(File('pubspec.yaml').readAsBytesSync()), throwsA(anything));
  });
}
