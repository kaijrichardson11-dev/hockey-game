// Every mascot must have a logo picture that the app can load and decode.
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/hockey_core.dart';
import 'package:hockey_dynasty/widgets/mascot_logo.dart';

void main() {
  testWidgets('all 32 mascot logos are bundled and decode', (tester) async {
    expect(mascots, hasLength(32));
    await tester.runAsync(() async {
      for (final m in mascots) {
        final data = await rootBundle.load(MascotLogo.assetOf(m));
        final codec =
            await ui.instantiateImageCodec(data.buffer.asUint8List());
        final image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (512, 512), reason: m.name);
        image.dispose();
        codec.dispose();
      }
    });
  });
}
