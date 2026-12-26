import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_hero.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_metrics.dart';

import '../support/artwork_fixture.dart';

class _Hero extends Mock with ChangeNotifier implements FluxerHeroController {
  @override
  final away = ValueNotifier(false);
  @override
  String get backdrop => 'http://server/backdrop';
}

class _Metrics extends Mock implements FluxerHomeMetrics {
  @override
  bool get wide => true;
}

void main() {
  testWidgets('el zoom de Escaparate no mueve ninguna capa: temblaría', (tester) async {
    CachedNetworkImageProvider.defaultCacheManager = FakeArtworkCacheManager(File('assets/images/logo_and_text.png'));
    addTearDown(PaintingBinding.instance.imageCache.clear);
    bool loaded() => tester.widgetList<RawImage>(find.byType(RawImage)).any((raw) => raw.image != null);
    await tester.runAsync(() async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: FluxerHeroBackdrop(hero: _Hero(), metrics: _Metrics()),
      ));
      for (var i = 0; i < 100 && !loaded(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    expect(loaded(), isTrue);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 6));

    final zoom = tester.widget<ScaleTransition>(find.byType(ScaleTransition));
    expect(zoom.scale.value, closeTo(1.065, 0.02));
    // La de la raíz ajusta a los píxeles de la pantalla.
    expect(tester.layers.whereType<TransformLayer>(), hasLength(1));
  });
}
