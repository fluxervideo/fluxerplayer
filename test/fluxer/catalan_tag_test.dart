// La etiqueta «CAT» de lo que está en una biblioteca en catalán.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_cards.dart';
import 'package:moonfin/fluxer/hub/fluxer_servers.dart';
import 'package:moonfin/fluxer/posters/fluxer_catalan_corner.dart';
import 'package:moonfin/fluxer/posters/fluxer_catalan_tag.dart';
import 'package:moonfin/fluxer/posters/fluxer_poster_info.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session extends Mock implements SessionRepository {}

class _Client extends Mock implements MediaServerClient {}

class _Items extends Mock implements ItemsApi {}

class _Images extends Mock implements ImageApi {}

void main() {
  testWidgets('en «Recomendado para ti» salen la calidad y «CAT»', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    final session = _Session();
    when(() => session.activeServerId).thenReturn('s');
    final items = _Items();
    when(() => items.getItems(ids: any(named: 'ids'), fields: any(named: 'fields'), enableTotalRecordCount: any(named: 'enableTotalRecordCount')))
        .thenAnswer((_) async => {
              'Items': [
                {'Id': 'cat', 'Type': 'Movie', 'Path': '/media/x-catala/a.mkv', 'Width': 1920},
                {'Id': 'cast', 'Type': 'Movie', 'Path': '/media/x/a.mkv', 'Width': 1920},
                {'Id': 'serie', 'Type': 'Series', 'Path': '/media/y-catala/a'},
              ],
            });
    final client = _Client();
    when(() => client.itemsApi).thenReturn(items);
    GetIt.instance
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<SessionRepository>(session)
      ..registerSingleton<MediaServerClient>(client);
    addTearDown(GetIt.instance.reset);
    await FluxerServers.add('s');

    Future<void> pump(String id, String type, {bool saga = false}) async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Center(
          child: FluxerWideCard(
            key: ValueKey('$id$saga'),
            item: AggregatedItem(id: id, serverId: 's', rawData: {'Name': id, 'Type': type, if (saga) 'FluxerSaga': true}),
            images: _Images(),
            width: 320,
            height: 180,
            watching: false,
            focused: false,
            focusColor: Colors.white,
            onTap: () {},
            onLongPress: () {},
            prefs: prefs,
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await pump('cat', 'Movie');
    expect(find.text('HD'), findsOneWidget);
    expect(find.byType(FluxerCatalanTag), findsOneWidget);
    await pump('cast', 'Movie');
    expect(find.text('HD'), findsOneWidget);
    expect(find.byType(FluxerCatalanTag), findsNothing);
    await pump('serie', 'Series');
    expect(find.text('HD'), findsNothing);
    expect(find.byType(FluxerCatalanTag), findsOneWidget);
    await pump('cat', 'Movie', saga: true);
    expect(find.byType(FluxerCatalanTag), findsNothing);

    // Las carátulas sin banda, y al cambiar de película en la misma tarjeta.
    for (final (id, shown) in [('cat', true), ('cast', false), ('serie', true), (null, false)]) {
      await tester.pumpWidget(MaterialApp(
        home: Center(child: FluxerCatalanMark(itemId: id, itemType: id == 'serie' ? 'Series' : 'Movie')),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byType(FluxerCatalanTag), shown ? findsOneWidget : findsNothing, reason: '$id');
    }
  });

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
