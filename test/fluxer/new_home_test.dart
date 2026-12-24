import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/models/home_row.dart';
import 'package:moonfin/data/models/media_bar_slide_item.dart';
import 'package:moonfin/data/models/media_bar_state.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/data/services/theme_music_service.dart';
import 'package:moonfin/data/viewmodels/media_bar_view_model.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_switch.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_rows.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_tiles.dart';
import 'package:moonfin/fluxer/topics/fluxer_topics.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/home/home_row_source.dart';
import 'package:moonfin/ui/screens/home/home_screen.dart';
import 'package:moonfin/ui/screensaver/screensaver_controller.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart' hide ImageType;
import 'package:shared_preferences/shared_preferences.dart';

class _Images extends Mock implements ImageApi {}

class _Playback extends Mock implements PlaybackManager {}

class _PlaybackState extends Mock implements PlayerState {}

class _Music extends Mock implements ThemeMusicService {}

class _Screensaver extends Mock implements ScreensaverController {}

class _Factory extends Mock implements MediaServerClientFactory {}

class _Client extends Mock implements MediaServerClient {}

class _Bar extends Mock implements MediaBarViewModel {}

class _Base extends ChangeNotifier implements HomeRowSource {
  _Base(this.rows);

  @override
  List<HomeRow> rows;
  final loaded = <int>[];
  final near = <String>[];

  void set(List<HomeRow> value) {
    rows = value;
    notifyListeners();
  }

  @override
  bool get isLoading => false;
  @override
  bool get hasDeferredSections => false;
  @override
  ImageApi imageApiForServer(String serverId) => _Images();
  @override
  Future<void> loadMoreForRow(int rowIndex) async => loaded.add(rowIndex);
  @override
  void loadSectionsNear(Iterable<HomeRow> nearRows) => near.addAll(nearRows.map((row) => row.id));
  @override
  Future<void> refresh({bool preserveExisting = true, bool newMediaBar = false}) async {}
}

HomeRow _row(String id, List<String> types, {HomeRowType type = HomeRowType.pluginDynamic, int? total}) => HomeRow(
      id: id,
      title: 'Fila $id',
      rowType: type,
      totalCount: total ?? types.length,
      items: [
        for (final (i, type) in types.indexed)
          AggregatedItem(id: '$id-$i', serverId: 's', rawData: {'Name': '$type $i', 'Type': type, 'ProductionYear': 2024}),
      ],
    );

List<HomeRow> _some() => [
      _row('resume', ['Movie', 'Episode'], type: HomeRowType.resume),
      _row('mixed', ['Movie', 'Series', 'Movie', 'Series', 'Movie', 'Movie', 'Series', 'Movie', 'Movie'], total: 40),
      _row('sagas', ['BoxSet', 'BoxSet']),
    ];

void main() {
  late UserPreferences prefs;

  setUpAll(() async {
    final fonts = FontLoader('Roboto');
    final icons = FontLoader('MaterialIcons');
    final root = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    if (Directory(root).existsSync()) {
      for (final file in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
        fonts.addFont(File('$root/$file').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      icons.addFont(File('$root/MaterialIcons-Regular.otf').readAsBytes().then((b) => ByteData.sublistView(b)));
      await fonts.load();
      await icons.load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    final getIt = GetIt.instance;
    getIt.registerSingleton<PreferenceStore>(store);
    getIt.registerSingleton<UserPreferences>(prefs);
    FluxerGaming.available = true;
  });

  tearDown(() async {
    FluxerGaming.available = false;
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    PlatformDetection.setTvMode(false);
    await GetIt.instance.reset();
  });

  List<String> ids(HomeRowSource source) => [for (final row in source.rows) row.id];

  test('apagado mientras no se elija, y entonces las filas son las de siempre', () async {
    final base = _Base(_some());
    final rows = FluxerNewHomeRows(base);
    addTearDown(rows.dispose);
    expect(FluxerNewHome.enabled, isFalse);
    expect(rows.rows, same(base.rows));
    await rows.loadMoreForRow(1);
    expect(base.loaded, [1]);

    await FluxerNewHome.toggle();
    expect(rows.sync(), isTrue);
    expect(rows.sync(), isFalse);
    expect(ids(rows).first, FluxerNewRow.tabs.id);

    await FluxerNewHome.toggle();
    expect(rows.sync(), isTrue);
    expect(rows.rows, same(base.rows));
  });

  test('el nuevo tiene todas las filas del de siempre, en su orden', () async {
    await prefs.set(FluxerNewHome.preference, true);
    final base = _Base(_some());
    final rows = FluxerNewHomeRows(base)..genres = [(key: 'g', name: 'Drama', image: null, route: () => '/g')];
    addTearDown(rows.dispose);
    expect(ids(rows), ['fluxer-new:tabs', 'resume', 'fluxer-new:buttons', 'mixed', 'sagas', 'fluxer-new:cards', 'fluxer-new:genres']);
    // La misma lista y las mismas filas mientras no cambie nada.
    expect(rows.rows, same(rows.rows));
    expect(rows.rows[3], same(base.rows[1]));
    await rows.loadMoreForRow(3);
    await rows.loadMoreForRow(0);
    expect(base.loaded, [1]);
  });

  test('las pestañas dejan solo lo suyo', () async {
    await prefs.set(FluxerNewHome.preference, true);
    final base = _Base(_some());
    final rows = FluxerNewHomeRows(base);
    addTearDown(rows.dispose);
    rows.tab = FluxerHomeTab.series;
    expect(ids(rows), ['fluxer-new:tabs', 'resume', 'mixed']);
    expect(rows.rows.last.items.map((item) => item.type).toSet(), {'Series'});
    expect(rows.rows.last.hasMore, isTrue);
    final mixed = rows.rows.last;
    base.set([...base.rows, _row('nueva', ['Movie'])]);
    expect(rows.rows.last, same(mixed));
    rows.tab = FluxerHomeTab.all;
    expect(ids(rows), containsAll(['resume', 'mixed', 'sagas', 'nueva']));
  });

  test('uno de cada por turnos, sin repetir', () {
    expect(fluxerInterleave([['a', 'b', 'c'], [], ['d', 'a']]), ['a', 'd', 'b', 'c']);
  });

  // ── En pantalla ────────────────────────────────────────────────────────────

  final shot = GlobalKey();

  Future<FluxerNewHomeRows> pump(WidgetTester tester, Size size, InterfaceLayout layout, {bool bar = true}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PlatformDetection.setInterfaceLayout(layout);
    PlatformDetection.setTvMode(layout == InterfaceLayout.tv);
    // Los dos estilos de destacados de Fluxer.
    await prefs.set(
      UserPreferences.mediaBarMode,
      size.width > 900 ? UserPreferences.mediaBarModeFluxerSlider : UserPreferences.mediaBarModeFluxer,
    );
    final state = _PlaybackState();
    when(() => state.isPlaying).thenReturn(false);
    when(() => state.playingStream).thenAnswer((_) => const Stream.empty());
    final playback = _Playback();
    when(() => playback.state).thenReturn(state);
    final screensaver = _Screensaver();
    when(() => screensaver.visible).thenReturn(ValueNotifier(false));
    final barModel = _Bar();
    final featured = [
      for (var i = 0; i < 6; i++)
        MediaBarSlideItem(itemId: '$i', serverId: 's', title: 'Destacado $i', overview: 'Resumen. ' * 20, year: 2024, genres: const ['Drama']),
    ];
    when(() => barModel.state).thenReturn(MediaBarReady(featured));
    when(() => barModel.items).thenReturn(featured);
    final getIt = GetIt.instance;
    getIt.registerSingleton<PlaybackManager>(playback);
    getIt.registerSingleton<PlaybackArbiter>(PlaybackArbiter());
    getIt.registerSingleton<ThemeMusicService>(_Music());
    final factory = _Factory();
    when(factory.getActiveClient).thenReturn(_Client());
    getIt.registerSingleton<MediaServerClientFactory>(factory);
    getIt.registerSingleton<ScreensaverController>(screensaver);
    await prefs.set(FluxerNewHome.preference, true);

    final base = _Base([
      _row('resume', ['Movie', 'Episode'], type: HomeRowType.resume),
      _row('mixed', List.generate(14, (i) => i.isEven ? 'Movie' : 'Series')),
      _row('sagas', List.filled(5, 'BoxSet')),
    ]);
    final rows = FluxerNewHomeRows(base)
      ..achievements = (owned: 9, total: 58)
      ..genres = [
        for (final name in ['Acción', 'Comedia', 'Terror', 'Ciencia ficción', 'Animación', 'Drama', 'Documental', 'Familia'])
          (key: name, name: name, image: null, route: () => '/g'),
      ]
      ..topics = [
        for (var i = 1; i < 6; i++)
          FluxerTopic.parse({
            'id': i,
            'name': 'Temática $i',
            'subtopics': [
              {'id': i, 'name': 'Sub', 'icon': 'science'},
            ],
          })!,
      ];
    addTearDown(rows.dispose);
    final atTop = ValueNotifier(true);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('es'),
      theme: ThemeData.dark(),
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: RepaintBoundary(
          key: shot,
          child: ColoredBox(color: const Color(0xFF0B0F1A), child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: HomeRowList(
                  viewModel: rows,
                  mediaBarViewModel: bar ? barModel : null,
                  prefs: prefs,
                  selectedItemNotifier: ValueNotifier(null),
                  onItemSelected: (_, {preserveBackground = false}) {},
                  isHoverPausedNotifier: ValueNotifier(false),
                  isScrolledToTopNotifier: atTop,
                  hostRoute: '/prueba',
                ),
              ),
              FluxerHomeSwitch(atTop: atTop),
            ],
          )),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    return rows;
  }

  Future<void> save(WidgetTester tester, String name) async {
    final dir = Platform.environment['NEW_HOME_SHOTS'];
    if (dir == null) return;
    await tester.runAsync(() async {
      final box = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }

  const sizes = {
    'escritorio': (Size(1600, 900), InterfaceLayout.desktop),
    'escritorio-estrecho': (Size(1000, 700), InterfaceLayout.desktop),
    'movil': (Size(390, 844), InterfaceLayout.phone),
    'movil-pequeno': (Size(320, 640), InterfaceLayout.phone),
    'movil-tumbado': (Size(844, 390), InterfaceLayout.phone),
    'tele': (Size(960, 540), InterfaceLayout.tv),
  };

  for (final MapEntry(key: name, value: (size, layout)) in sizes.entries) {
    testWidgets('se ve entero en $name', (tester) async {
      await pump(tester, size, layout);
      expect(tester.takeException(), isNull);
      await save(tester, '$name-0');
      final list = find.byType(Scrollable).evaluate().map((e) => (e as StatefulElement).state as ScrollableState).firstWhere(
            (state) => state.position.axis == Axis.vertical && state.position.maxScrollExtent > 200,
          );
      final seen = <String>{};
      for (var i = 1; i < 12; i++) {
        seen.addAll(tester.widgetList<FluxerHomeTileView>(find.byType(FluxerHomeTileView)).map((tile) => '${tile.row.name}:${tile.tile.id}'));
        final at = list.position.pixels;
        list.position.jumpTo((at + size.height * 0.75).clamp(0, list.position.maxScrollExtent));
        // En la tele las filas se dibujan poco a poco.
        for (var frame = 0; frame < 25; frame++) {
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(tester.takeException(), isNull);
        if (list.position.pixels == at) break;
        await save(tester, '$name-$i');
      }
      expect(seen, containsAll(['tabs:all', 'tabs:movies', 'buttons:genres', 'buttons:account', 'cards:surprise', 'genres:Acción', 'topics:1']));
      await close(tester);
    });
  }

  testWidgets('en el móvil se pulsa una pestaña y quedan solo las series', (tester) async {
    final rows = await pump(tester, const Size(390, 844), InterfaceLayout.phone, bar: false);
    await tester.tap(find.text('Series'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(rows.tab, FluxerHomeTab.series);
    expect(tester.takeException(), isNull);
    expect(tester.widgetList<FluxerHomeTileView>(find.byType(FluxerHomeTileView)).firstWhere((t) => t.tile.id == 'series').tile.selected, isTrue);
    expect(find.text('Fila sagas'), findsNothing);
    await save(tester, 'movil-series');
    await close(tester);
  });

  testWidgets('los ocho botones caben en dos filas en un móvil pequeño', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var opened = '';
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: FluxerHomeButtonGrid(
          tiles: [
            for (final name in ['Plataformas', 'Sagas', 'Géneros', 'Temáticas', 'Sorpréndeme', 'Mis logros', 'Fluxer Quiz', 'Mi cuenta'])
              FluxerHomeTile(id: name, label: name, open: (_) => opened = name),
          ],
          width: 284,
          height: 174,
          rows: 2,
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(find.byKey(const ValueKey('Temáticas'))).dy, tester.getTopLeft(find.byKey(const ValueKey('Plataformas'))).dy);
    expect(tester.getBottomRight(find.byKey(const ValueKey('Mi cuenta'))).dy, tester.getBottomRight(find.byType(FluxerHomeButtonGrid)).dy);
    await tester.tap(find.byKey(const ValueKey('Mi cuenta')));
    expect(opened, 'Mi cuenta');
  });

  testWidgets('con el ratón se vuelve al de siempre desde el botón de arriba', (tester) async {
    final rows = await pump(tester, const Size(1600, 900), InterfaceLayout.desktop);
    await tester.tap(find.text('Inicio de siempre').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(FluxerNewHome.enabled, isFalse);
    expect(rows.sync(), isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(FluxerHomeTileView), findsNothing);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('con el mando se baja por todas las filas y se elige la pestaña', (tester) async {
    final rows = await pump(tester, const Size(960, 540), InterfaceLayout.tv);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    String? focused() => tester
        .widgetList<FluxerHomeTileView>(find.byType(FluxerHomeTileView))
        .where((tile) => tile.focused)
        .map((tile) => '${tile.row.name}:${tile.tile.id}')
        .firstOrNull;

    final path = <String?>[focused()];
    for (var i = 0; i < 9; i++) {
      await press(LogicalKeyboardKey.arrowDown);
      path.add(focused());
      if (i < 4) await save(tester, 'tele-mando-$i');
    }
    expect(tester.takeException(), isNull);
    expect(path.whereType<String>().toSet(), containsAll(['tabs:all', 'buttons:libraries', 'cards:surprise', 'genres:Acción', 'topics:1']));

    for (var i = 0; i < 9 && focused() != 'tabs:all'; i++) {
      await press(LogicalKeyboardKey.arrowUp);
    }
    expect(focused(), 'tabs:all');
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.select);
    expect(rows.tab, FluxerHomeTab.movies);
    expect(focused(), 'tabs:movies');
    await close(tester);
  });
}
