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

  test('every SVGA file in the app can be read', () {
    final files = Directory('assets/svga').listSync().whereType<File>().where((f) => f.path.endsWith('.svga')).toList();
    expect(files.length, greaterThanOrEqualTo(9));
    for (final f in files) {
      final d = SvgaData.parse(f.readAsBytesSync());
      expect(d.frames, greaterThan(0), reason: f.path);
      expect(d.sprites, isNotEmpty, reason: f.path);
      for (final s in d.sprites) {
        for (final fr in s.frames) {
          if (fr.clip.isNotEmpty) svgPath(fr.clip); // clip masks must parse
        }
      }
    }
  });

  test('refuses junk instead of crashing', () {
    expect(() => SvgaData.parse(File('pubspec.yaml').readAsBytesSync()), throwsA(anything));
  });
}
