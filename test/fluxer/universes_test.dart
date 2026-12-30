import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/universes/fluxer_universe_sagas_view.dart';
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
    {
      final flutter = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
      for (final (family, file) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
        final font = File('$flutter/$file');
        if (font.existsSync()) await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())))).load();
      }
      final literata = File('assets/fonts/Literata-SemiBold.ttf').readAsBytesSync();
      await (FontLoader('Literata')..addFont(Future.value(ByteData.sublistView(literata)))).load();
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

  // Un universo repartido: dos sagas, y lo demás en «Otros».
  final split = FluxerUniverse.parse({
    'id': 1,
    'name': 'Harry Potter',
    'movies': 3,
    'series': 1,
    'sagas': [
      {'id': 7, 'name': 'Harry Potter', 'image': null, 'keys': ['movie:1', 'movie:2', 'movie:9']},
      {'id': 8, 'name': 'Series', 'keys': ['series:1']},
      {'id': 9, 'name': 'Sin nada', 'keys': ['movie:99']},
      {'id': 10, 'name': 'Por llegar', 'keys': [], 'total': 2},
    ],
    'items': [{'media_type': 'movie', 'tmdb_id': 1, 'items': []}],
  })!;
  FluxerUniverseTitles splitTitles({bool started = true}) => FluxerUniverseTitles.of({
        'movie:1': _item('m1', 'Harry Potter 1', 2001, seen: started),
        'movie:2': _item('m2', 'Harry Potter 2', 2002),
        // El mismo id que la película.
        'series:1': _item('s1', 'La serie', 2026, type: 'Series', left: 10),
        'movie:3': _item('m3', 'El documental', 2026),
      });

  test('las sagas de un universo y lo que le toca ver', () {
    final titles = splitTitles();
    List<String> ids(Iterable<AggregatedItem> items) => [for (final item in items) item.id];
    expect([for (final tile in titles.tiles(split)) (tile.saga?.id, ids(tile.items).join(' '))], [(7, 'm1 m2'), (8, 's1'), (10, ''), (null, 'm3')]);
    // Sin nada que abrir en ninguna, no hay cuadros.
    expect(FluxerUniverseTitles.of(const {}).tiles(split), isEmpty);
    expect(ids(titles.next(split, 3)), ['m2', 's1', 'm3']);
    expect(ids(titles.next(split, 9)), ['m2', 's1', 'm3', 'm1']);
    expect((titles.started, splitTitles(started: false).started), (true, false));
    // Sin repartir no hay cuadros: salen los títulos.
    expect(titles.tiles(_universe), isEmpty);
  });

  for (final (name, size) in [('tele', const Size(1280, 720)), ('pc', const Size(1920, 1000)), ('apaisado', const Size(800, 360)), ('movil', const Size(390, 844))]) {
    testWidgets('las sagas: $name', (tester) async {
      screen(tester, size);
      final harness = _Harness();
      final tall = size.height > size.width;
      Widget view() => harness.app(
            body: FluxerUniverseSagasView(
              universe: split,
              titles: splitTitles(),
              backdropOf: (_, _) => null,
              onBack: () => harness.opened.add('back'),
              onHome: () => harness.opened.add('home'),
              onAll: () => harness.opened.add('all'),
              onSearch: () => harness.opened.add('search'),
              onOpen: (tile) => harness.opened.add(tile.saga?.name ?? 'others'),
            ),
          );
      await tester.pumpWidget(view());
      await settle(tester);
      await press(tester, tall ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowRight);
      await _shot(tester, 'sagas_$name');
      expect(find.text('Has visto 1 de 4'), findsOneWidget);
      expect(find.text('2 películas · 1 vista'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.enter);
      expect(harness.opened.removeLast(), 'Series');
      await press(tester, tall ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowRight, 3);
      await press(tester, LogicalKeyboardKey.enter);
      expect(harness.opened.removeLast(), 'others');
      // Arriba: «Ver todo», la lupa, y hacia el otro lado la flecha.
      await press(tester, LogicalKeyboardKey.arrowUp, tall ? 4 : 1);
      await press(tester, LogicalKeyboardKey.enter);
      expect(harness.opened.removeLast(), 'all');
      await press(tester, LogicalKeyboardKey.arrowRight, 2);
      await press(tester, LogicalKeyboardKey.enter);
      expect(harness.opened.removeLast(), 'search');
      await press(tester, LogicalKeyboardKey.arrowLeft, 4);
      await press(tester, LogicalKeyboardKey.enter);
      expect(harness.opened.removeLast(), 'back');
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.enter);
      expect(harness.opened.removeLast(), tall ? 'Harry Potter' : 'others');
      await tester.tap(find.text('Ver todo'));
      expect(harness.opened.removeLast(), 'all');
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('la lista de universos', (tester) async {
    final harness = _Harness();
    Widget list(List<FluxerUniverse>? universes) => harness.app(
          body: FluxerUniversesView(
            universes: universes,
            titles: {1: splitTitles()},
            loading: false,
            posterOf: (_, _) => null,
            backdropOf: (_, _) => null,
            onBack: () => harness.opened.add('back'),
            onRetry: () => harness.opened.add('retry'),
            onOpen: (universe) => harness.opened.add(universe.name),
          ),
        );
    final all = [split, const FluxerUniverse(id: 2, name: 'Star Wars', movies: 20, series: 1), const FluxerUniverse(id: 3, name: 'Avatar', movies: 3)];
    screen(tester, const Size(1280, 720));
    await tester.pumpWidget(list(all));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await _shot(tester, 'lista');
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'Star Wars');
    expect(find.text('20 películas · 1 serie'), findsOneWidget);
    // La última fila tiene uno solo.
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'Avatar');

    // Ordenar por nombre.
    await press(tester, LogicalKeyboardKey.arrowUp, 2);
    await press(tester, LogicalKeyboardKey.arrowRight, 2);
    await press(tester, LogicalKeyboardKey.enter);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.enter);
    await settle(tester);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'Avatar');

    // Un filtro: solo el empezado.
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.enter);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.enter);
    await settle(tester);
    expect(find.text('Empezados'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'Harry Potter');
    expect(find.text('20 películas · 1 serie'), findsNothing);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowLeft, 3);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'back');
    await close(tester);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(list(all));
    await settle(tester);
    await _shot(tester, 'lista_movil');
    await tester.tap(find.text('3 películas'));
    expect(harness.opened.removeLast(), 'Avatar');

    await tester.pumpWidget(list(null));
    await settle(tester);
    await tester.tap(find.text('Reintentar'));
    expect(harness.opened.removeLast(), 'retry');
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('con el ratón encima, igual que con el mando', (tester) async {
    final harness = _Harness();
    screen(tester, const Size(1280, 720));
    final all = [for (var i = 1; i <= 12; i++) FluxerUniverse(id: i, name: 'Universo $i', movies: i + 1)];
    await tester.pumpWidget(harness.app(
      body: FluxerUniversesView(
        universes: all,
        titles: const {},
        loading: false,
        posterOf: (_, _) => null,
        backdropOf: (_, _) => null,
        onBack: () {},
        onRetry: () {},
        onOpen: (universe) => harness.opened.add(universe.name),
      ),
    ));
    await settle(tester);
    double scaleOf(String text) => tester
        .widgetList<AnimatedScale>(find.ancestor(of: find.text(text), matching: find.byType(AnimatedScale)))
        .fold(1.0, (scale, widget) => scale * widget.scale);
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    // El cuarto está a medias abajo: se elige y la lista no se mueve.
    final where = tester.getCenter(find.text('5 películas'));
    await mouse.moveTo(where);
    await settle(tester);
    expect((scaleOf('5 películas') > 1, scaleOf('2 películas')), (true, 1));
    expect(tester.getCenter(find.text('5 películas')).dy, closeTo(where.dy, 3));
    // Y el teclado sigue desde ahí.
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'Universo 3');
    // Los botones de arriba también.
    await mouse.moveTo(tester.getCenter(find.text('Filtros')));
    await settle(tester);
    expect(scaleOf('Filtros') > 1, isTrue);

    await tester.pumpWidget(harness.app(
      body: FluxerUniverseSagasView(
        universe: split,
        titles: splitTitles(),
        backdropOf: (_, _) => null,
        onBack: () {},
        onHome: () {},
        onAll: () => harness.opened.add('all'),
        onSearch: () {},
        onOpen: (tile) => harness.opened.add(tile.saga?.name ?? 'others'),
      ),
    ));
    await settle(tester);
    final series = tester.getCenter(find.text('Series'));
    await mouse.moveTo(series);
    await settle(tester);
    expect(scaleOf('Series') > 1, isTrue);
    expect(tester.getCenter(find.text('Series')).dx, closeTo(series.dx, 6));
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'Series');
    await mouse.moveTo(tester.getCenter(find.text('Ver todo')));
    await settle(tester);
    expect((scaleOf('Ver todo') > 1, scaleOf('Series')), (true, 1));
    await press(tester, LogicalKeyboardKey.enter);
    expect(harness.opened.removeLast(), 'all');

    await tester.pumpWidget(harness.app());
    await settle(tester);
    await mouse.moveTo(tester.getCenter(find.text('Series (1)')));
    await settle(tester);
    expect(scaleOf('Series (1)') > 1, isTrue);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
