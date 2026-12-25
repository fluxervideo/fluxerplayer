import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/player/fluxer_logo_light.dart';
import 'package:moonfin/fluxer/player/fluxer_season_logo.dart';

void main() {
  test('un nombre que no se conoce: el normal', () {
    expect(FluxerSeasonLogo.named('christmas'), FluxerSeasonLogo.christmas);
    expect(FluxerSeasonLogo.named('normal'), isNull);
    expect(FluxerSeasonLogo.named('futuro'), isNull);
    expect(FluxerSeasonLogo.named(null), isNull);
  });

  Widget app({bool still = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            child: ColoredBox(
              color: Colors.black,
              child: Center(
                child: Wrap(
                  spacing: 90,
                  runSpacing: 90,
                  children: [for (final s in [null, ...FluxerSeasonLogo.values]) FluxerLogoLight(size: 150, season: s)],
                ),
              ),
            ),
          ),
        ),
      );

  Future<List<int>> shot(WidgetTester tester, String name) async => (await tester.runAsync(() async {
        final box = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
        final image = await box.toImage();
        final folder = Platform.environment['FLUXER_SHOTS'];
        if (folder != null) {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$folder/logos_$name.png').writeAsBytesSync(png!.buffer.asUint8List());
        }
        return (await image.toByteData())!.buffer.asUint8List();
      }))!;

  testWidgets('se dibujan todos y se mueven', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1300, 640));
    await tester.pumpWidget(app());
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 170));
      if (i == 12) await shot(tester, 'a');
    }
    await shot(tester, 'b');
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin animaciones, solo se mueve la luz', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1300, 640));
    await tester.pumpWidget(app(still: true));
    await tester.pump(const Duration(milliseconds: 400));
    final before = await shot(tester, 'quieto');
    // Una vuelta entera de la luz después, todo está igual.
    await tester.pump(const Duration(milliseconds: 1600 * 4));
    expect(await shot(tester, 'quieto2'), before);
  });
}
