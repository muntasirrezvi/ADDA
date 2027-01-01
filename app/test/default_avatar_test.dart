import 'package:adda/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('without a photo the picture follows the gender', (t) async {
    for (final (preset, asset) in const [(90, 'assets/ui/a-av3.webp'), (91, 'assets/ui/a-av0.webp')]) {
      await t.pumpWidget(MaterialApp(home: Avatar(profile: {'username': 'x', 'avatar_preset': preset}, size: 48, decor: false)));
      final image = t.widget<Image>(find.byType(Image)).image;
      expect((image is ResizeImage ? image.imageProvider : image), AssetImage(asset));
    }
  });
}
