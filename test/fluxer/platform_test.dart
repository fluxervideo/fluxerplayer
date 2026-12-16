import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/platforms/fluxer_platform.dart';
import 'package:moonfin/fluxer/platforms/fluxer_platform_view.dart';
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
    File('$_shots/platform_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

AggregatedItem _item(int i, {String type = 'Movie', List<String> genres = const ['Drama'], double? rating}) =>
    AggregatedItem(id: '$i', serverId: 's', rawData: {
      'Name': 'Título $i',
      'Type': type,
      'Genres': genres,
      'ProductionYear': 2000 + i % 20,
      'CommunityRating': rating ?? (i % 90) / 10,
      'DateCreated': DateTime.utc(2026).add(Duration(hours: i)).toIso8601String(),
    });

final _library = [
  for (var i = 0; i < 100; i++)
    _item(i, type: i.isEven ? 'Movie' : 'Series', genres: i % 10 == 0 ? const ['Documental', 'Acción'] : const ['Drama']),
];

class _Harness {
  final opened = <String>[];
  bool fail = false;

  Widget app({String? hero}) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Roboto'),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RepaintBoundary(
          key: _boundary,
          child: Scaffold(
            backgroundColor: const Color(0xFF05060F),
            body: FluxerPlatformView(
              name: 'Netflix',
              heroImage: hero,
              load: () async => fail ? throw Exception() : _library,
              imageOf: (_, _) => null,
              onBack: () => opened.add('back'),
              onHome: () => opened.add('home'),
              onSettings: () => opened.add('settings'),
              onFavorite: () => opened.add('favorite'),
              onOpen: (item) => opened.add(item.id),
              onMenu: (_, _) {},
            ),
          ),
        ),
      );
}

void main() {
  setUpAll(() async {
    final folder = Directory.systemTemp.createTempSync('fluxer_platform');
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

  test('pestañas, géneros, orden y búsqueda', () {
    final titles = FluxerPlatformTitles(_library);
    expect(titles.tabs, FluxerPlatformTab.values);
    expect(titles.genres(FluxerPlatformTab.all).map((g) => g.$1), ['Acción', 'Documental', 'Drama']);
    expect(titles.of(FluxerPlatformTab.documentaries), hasLength(10));
    expect(titles.list().first.id, '99');
    expect(titles.list(genre: 'Documental', sort: FluxerPlatformSort.name).first.id, '0');
    expect(titles.list(query: 'TITULO 42').single.id, '42');
    expect(titles.list(tab: FluxerPlatformTab.series).every((i) => i.type == 'Series'), isTrue);

    final few = FluxerPlatformTitles([_item(1), _item(2)]);
    expect(few.tabs, [FluxerPlatformTab.all, FluxerPlatformTab.movies]);
    expect(few.rows, isEmpty);

    // Con cuatro votos no es la mejor.
    final rated = FluxerPlatformTitles([..._library, _item(200, rating: 10)]);
    expect(rated.rows.first.first.id, isNot('200'));
    expect(rated.rows.first, hasLength(FluxerPlatformTitles.rowLimit));
  });

  for (final size in const [Size(960, 540), Size(1920, 1080), Size(1280, 720), Size(360, 740), Size(740, 360)]) {
    testWidgets('cabe todo en $size', (tester) async {
      screen(tester, size);
      await tester.pumpWidget(_Harness().app(hero: size.width > size.height ? 'https://hub.example/x.jpg' : null));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('100 títulos'), findsOneWidget);
      expect(find.text('Documentales'), findsOneWidget);
      await _shot(tester, '${size.width.toInt()}x${size.height.toInt()}');
      await close(tester);
    });
  }

  testWidgets('con el mando: botones, pestañas, filas y cuadrícula', (tester) async {
    screen(tester, const Size(1280, 720));
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await settle(tester);

    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.enter);
    expect(h.opened, ['favorite']);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.enter);
    expect(h.opened.last, 'back');

    // De los botones a la segunda fila: las últimas en llegar.
    await press(tester, LogicalKeyboardKey.arrowDown, 4);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.enter);
    expect(h.opened.last, '98');
    await press(tester, LogicalKeyboardKey.arrowDown);
    await _shot(tester, 'grid');
    await press(tester, LogicalKeyboardKey.enter);
    expect(h.opened.last, '99');

    // Arriba otra vez y a «Películas»: sin filas, solo la cuadrícula.
    await press(tester, LogicalKeyboardKey.arrowUp, 3);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Mejor valorados en Netflix'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Mejor valorados en Netflix'), findsNothing);
    expect(find.text('50 títulos'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.enter);
    expect(h.opened.last, '98');
    await close(tester);
  });

  testWidgets('con el mando: elegir un género y buscar', (tester) async {
    screen(tester, const Size(1280, 720));
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await settle(tester);
    await press(tester, LogicalKeyboardKey.arrowRight, 4);
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Todos los géneros'), findsOneWidget);
    await _shot(tester, 'genres');
    await press(tester, LogicalKeyboardKey.arrowDown, 2);
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.text('10 títulos'), findsWidgets);

    await press(tester, LogicalKeyboardKey.arrowRight, 2);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.enterText(find.byType(TextField), 'nada de esto');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);
    expect(find.text('No hay nada con esos filtros.'), findsOneWidget);
    await _shot(tester, 'empty');
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('si falla se puede reintentar', (tester) async {
    screen(tester, const Size(360, 740));
    final h = _Harness()..fail = true;
    await tester.pumpWidget(h.app());
    await settle(tester);
    expect(find.text('No se han podido cargar los títulos.'), findsOneWidget);
    h.fail = false;
    await tester.tap(find.text('Reintentar'));
    await settle(tester);
    expect(find.text('100 títulos'), findsOneWidget);
    await close(tester);
  });
}
