import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/universes/fluxer_universe_view.dart';
import 'package:moonfin/fluxer/universes/fluxer_universes.dart';
import 'package:moonfin/fluxer/universes/fluxer_universes_screen.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Con la variable FLUXER_SHOTS (una carpeta) guarda las capturas.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/universe_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

AggregatedItem _item(String id, String name, int year, {String type = 'Movie', List<String> genres = const ['Aventura'], bool seen = false, double rating = 7, int? left}) =>
    AggregatedItem(id: id, serverId: 's', rawData: {
      'Name': name,
      'Type': type,
      'Genres': genres,
      'ProductionYear': year,
      'CommunityRating': rating,
      'RecursiveItemCount': ?(type == 'Series' ? 10 : null),
      'UserData': {'Played': seen, 'UnplayedItemCount': ?left},
    });

List<AggregatedItem> _library({bool seen = false}) => [
      for (var i = 1; i <= 8; i++) _item('m$i', 'Harry Potter $i', 2000 + i, seen: seen || i <= 2, rating: i.toDouble()),
      _item('s1', 'Harry Potter', 2026, type: 'Series', left: 4),
      _item('d1', 'Descubriendo a Harry', 2026, genres: const ['Documental']),
      _item('c1', 'Los magos de la repostería', 2024, type: 'Series', genres: const ['Reality'], left: 10),
      _item('a1', 'Lego: El Jedi', 2020, genres: const ['Animación', 'Aventura']),
    ];

const _universe = FluxerUniverse(
  id: 1,
  name: 'Harry Potter',
  description: 'Hogwarts, los animales fantásticos y todo lo que rodea al mundo mágico.',
  movies: 10,
  series: 2,
);

class _Harness {
  final opened = <String>[];

  Widget app({Widget? body, FluxerUniverseTitles? titles}) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Roboto'),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RepaintBoundary(
          key: _boundary,
          child: Scaffold(
            backgroundColor: const Color(0xFF05060F),
            body: body ??
                FluxerUniverseView(
                  universe: _universe,
                  titles: titles ?? FluxerUniverseTitles(_library()),
                  imageOf: (_, _) => null,
                  posterWidth: 150,
                  onBack: () => opened.add('back'),
                  onSettings: () => opened.add('settings'),
                  onOpen: (item) => opened.add(item.id),
                  onMenu: (_, _) {},
                ),
          ),
        ),
      );
}

void main() {
  setUpAll(() async {
    final folder = Directory.systemTemp.createTempSync('fluxer_universe');
    addTearDown(() => folder.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => folder.path,
    );
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
    if (_shots != null) {
      final flutter = '/home/devilgaia/flutter/bin/cache/artifacts/material_fonts';
      for (final (family, file) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
        final font = File('$flutter/$file');
        if (font.existsSync()) await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())))).load();
      }
    }
  });

  void screen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  test('apartados, filtros, orden y búsqueda', () {
    final titles = FluxerUniverseTitles(_library());
    expect(titles.kinds, FluxerUniverseKind.values);
    expect([for (final kind in titles.kinds) titles.count(kind)], [8, 1, 1, 2]);
    expect(titles.watched, 2);
    List<String> ids(List<(FluxerUniverseKind, List<AggregatedItem>)> sections) => [for (final s in sections) for (final i in s.$2) i.id];
    expect(ids(titles.sections()).take(2), ['m1', 'm2']);
    expect(ids(titles.sections(sort: FluxerUniverseSort.newest)).first, 'm8');
    expect(ids(titles.sections(sort: FluxerUniverseSort.rating)).first, 'm8');
    expect(ids(titles.sections(status: FluxerUniverseStatus.watched)), ['m1', 'm2']);
    expect(ids(titles.sections(status: FluxerUniverseStatus.started)), ['s1']);
    expect(ids(titles.sections(status: FluxerUniverseStatus.unwatched)), isNot(contains('s1')));
    expect(ids(titles.sections(query: 'REPOSTERIA')), ['c1']);
    expect(ids(titles.sections(kind: FluxerUniverseKind.extras)), ['c1', 'd1']);
    expect(titles.sections(query: 'nada'), isEmpty);
  });

  test('lo que manda el Hub', () {
    final universe = FluxerUniverse.parse({'id': 3, 'name': 'Star Wars', 'description': null, 'card_image': '', 'movies': 20, 'series': 5})!;
    expect((universe.name, universe.description, universe.cardImage, universe.movies), ('Star Wars', '', null, 20));
    expect(FluxerUniverse.parse({'name': 'sin id'}), isNull);
  });

  testWidgets('con el mando', (tester) async {
    screen(tester, const Size(1280, 720));
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await settle(tester);
    expect(find.text('Has visto 2 de 12'), findsOneWidget);
    await _shot(tester, 'tele');

    // A los títulos, y de un apartado al siguiente.
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'm2');
    await press(tester, LogicalKeyboardKey.arrowDown, 2);
    await _shot(tester, 'tele_series');
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 's1');

    // Al volver con otros datos, sigue en el mismo.
    await tester.pumpWidget(harness.app(titles: FluxerUniverseTitles(_library(seen: true))));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 's1');

    // Hasta el final, y arriba del todo.
    await press(tester, LogicalKeyboardKey.arrowDown, 6);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), anyOf('c1', 'd1'));
    await press(tester, LogicalKeyboardKey.arrowUp, 9);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'back');

    // Un apartado, y un filtro que lo deja vacío: abajo, se quitan.
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowRight, 2);
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Harry Potter 1'), findsNothing);
    await press(tester, LogicalKeyboardKey.arrowRight, 3);
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.textContaining('A medias'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown, 3);
    await press(tester, LogicalKeyboardKey.enter);
    await settle(tester);
    expect(find.text('Vistas'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await settle(tester);
    expect(find.text('Has visto 8 de 12'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('en el móvil', (tester) async {
    screen(tester, const Size(390, 844));
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await settle(tester);
    await _shot(tester, 'movil');
    await tester.tap(find.text('Series (1)'));
    await settle(tester);
    expect(find.text('Harry Potter 1'), findsNothing);
    await tester.tap(find.byIcon(Icons.search_rounded));
    await settle(tester);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('la lista de universos', (tester) async {
    final harness = _Harness();
    Widget list(List<FluxerUniverse>? universes, {double scale = 1}) => harness.app(
          body: FluxerUniversesView(
            universes: universes,
            loading: false,
            onBack: () {},
            onRetry: () => harness.opened.add('retry'),
            onOpen: (universe) => harness.opened.add(universe.name),
          ),
        );
    const both = [_universe, FluxerUniverse(id: 2, name: 'Star Wars', movies: 20, series: 1)];
    screen(tester, const Size(1280, 720));
    await tester.pumpWidget(list(both));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await _shot(tester, 'lista');
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'Star Wars');
    expect(find.text('20 películas · 1 serie'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(list(both));
    await settle(tester);
    await _shot(tester, 'lista_movil');

    await tester.pumpWidget(list(null));
    await settle(tester);
    await tester.tap(find.byType(FilledButton));
    expect(harness.opened.removeLast(), 'retry');
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
