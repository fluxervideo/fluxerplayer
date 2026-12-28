// La etiqueta «CAT» de lo que está en una biblioteca en catalán.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonfin/fluxer/posters/fluxer_catalan_tag.dart';
import 'package:moonfin/fluxer/posters/fluxer_poster_info.dart';

void main() {
  test('por la carpeta, no por el título', () {
    expect(FluxerCatalanTag.isCatalan('/media/series/anime-catala/1998/Sakura/S01E01.mp4'), isTrue);
    expect(FluxerCatalanTag.isCatalan(r'D:\Series\Anime-Catala\Sakura'), isTrue);
    expect(FluxerCatalanTag.isCatalan('/media/series/anime/1998/Sakura/S01E01.mkv'), isFalse);
    expect(FluxerCatalanTag.isCatalan('/media/peliculas/Historia catala (2001)/a.mkv'), isFalse);
    expect(FluxerCatalanTag.isCatalan(null), isFalse);
  });

  test('películas, series y episodios la llevan', () {
    for (final type in ['Movie', 'Series', 'Episode']) {
      expect(FluxerPosterInfo.fromRaw({'Type': type, 'Path': '/media/x-catala/a', 'Width': 1920})!.catalan, isTrue);
      expect(FluxerPosterInfo.fromRaw({'Type': type, 'Path': '/media/x/a', 'Width': 1920})!.catalan, isFalse);
    }
  });

  testWidgets('cabe en la banda más estrecha', (tester) async {
    for (final quality in FluxerPosterQuality.values) {
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
            width: 70,
            height: 16,
            child: FluxerPosterBandView(info: FluxerPosterInfo(FluxerPosterKind.movie, quality, catalan: true)),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.byType(FluxerCatalanTag), findsOneWidget);
    }
  });
}
