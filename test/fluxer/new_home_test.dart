import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/models/home_row.dart';
import 'package:moonfin/data/models/media_bar_slide_item.dart';
import 'package:moonfin/data/models/media_bar_state.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/data/services/theme_music_service.dart';
import 'package:moonfin/data/viewmodels/media_bar_view_model.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_bar.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_cards.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_hero.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_page.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_rows.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_tiles.dart';
import 'package:moonfin/fluxer/media_bar/fluxer_slider_view.dart';
import 'package:moonfin/fluxer/topics/fluxer_topics.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/home/home_row_source.dart';
import 'package:moonfin/ui/screensaver/screensaver_controller.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_navbar.dart';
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

class _Session extends Mock implements SessionRepository {}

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

/// En el móvil, con lo que tapan los botones de abajo.
Widget _barBelow(InterfaceLayout layout, Widget page) =>
    layout == InterfaceLayout.phone ? BottomNavInsetScope(height: 64, child: page) : page;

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

  List<String> ids(FluxerNewHomeModel model, {bool sideBySide = false}) =>
      [for (final section in model.sections(sideBySide: sideBySide)) section.id];

  test('apagado mientras no se elija', () async {
    expect(FluxerNewHome.enabled, isFalse);
    await FluxerNewHome.toggle();
    expect(FluxerNewHome.enabled, isTrue);
  });

  test('tiene todas las filas del de siempre, en su orden y al final', () async {
    final base = _Base(_some());
    final model = FluxerNewHomeModel(base)..genres = [(key: 'g', name: 'Drama', image: null, route: () => '/g')];
    addTearDown(model.dispose);
    expect(ids(model), ['resume', 'cards', 'tiles', 'genres', 'mixed', 'sagas']);
    expect(model.sections(sideBySide: false)[4].rows.single, same(base.rows[1]));
    await model.loadMore(base.rows[1]);
    await model.loadMore(base.rows[0]);
    expect(base.loaded, [1]);
  });

  test('con pocos a medias, lo recomendado va en la misma línea', () {
    final model = FluxerNewHomeModel(_Base(_some()))..recommended = _row('rec', ['Movie', 'Series']);
    addTearDown(model.dispose);
    expect(model.sections(sideBySide: true).first.rows.map((row) => row.id), ['resume', 'rec']);
    expect(ids(model).take(2), ['resume', FluxerNewHomeModel.recommendedId]);
  });

  test('las pestañas dejan solo lo suyo', () {
    final base = _Base(_some());
    final model = FluxerNewHomeModel(base)..tab = FluxerHomeTab.series;
    addTearDown(model.dispose);
    expect(ids(model), ['resume', 'mixed']);
    final mixed = model.sections(sideBySide: false).last.rows.single;
    expect(mixed.items.map((item) => item.type).toSet(), {'Series'});
    expect(mixed.hasMore, isTrue);
    base.set([...base.rows, _row('nueva', ['Movie'])]);
    expect(model.sections(sideBySide: false).last.rows.single, same(mixed));
    model.tab = FluxerHomeTab.all;
    expect(ids(model), containsAll(['resume', 'mixed', 'sagas', 'nueva']));
  });

  test('uno de cada por turnos, sin repetir', () {
    expect(fluxerInterleave([['a', 'b', 'c'], [], ['d', 'a']]), ['a', 'd', 'b', 'c']);
  });

  // ── En pantalla ────────────────────────────────────────────────────────────

  final shot = GlobalKey();

  Future<FluxerNewHomeModel> pump(WidgetTester tester, Size size, InterfaceLayout layout, {bool bar = true}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PlatformDetection.setInterfaceLayout(layout);
    PlatformDetection.setTvMode(layout == InterfaceLayout.tv);
    final session = _Session();
    when(() => session.activeServerId).thenReturn('s');
    when(() => session.activeUserId).thenReturn('u');
    GetIt.instance.registerSingleton<SessionRepository>(session);
    FluxerQuiz.available.value = {?FluxerHubClient.activeOwner};
    addTearDown(() => FluxerQuiz.available.value = const {});
    final state = _PlaybackState();
    when(() => state.isPlaying).thenReturn(false);
    when(() => state.playingStream).thenAnswer((_) => const Stream.empty());
    final playback = _Playback();
    when(() => playback.state).thenReturn(state);
    final screensaver = _Screensaver();
    when(() => screensaver.visible).thenReturn(ValueNotifier(false));
    final barModel = _Bar();
    final featured = [
      if (bar)
        for (var i = 0; i < 12; i++)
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

    final model = FluxerNewHomeModel(_Base([
      _row('resume', ['Movie', 'Episode'], type: HomeRowType.resume),
      _row('mixed', List.generate(14, (i) => i.isEven ? 'Movie' : 'Series')),
      _row('sagas', List.filled(5, 'BoxSet')),
    ]))
      ..recommended = _row('rec', List.generate(8, (i) => i.isEven ? 'Movie' : 'Series'))
      ..dailyScore = 3029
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
    addTearDown(model.dispose);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('es'),
      theme: ThemeData.dark(),
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: RepaintBoundary(
          key: shot,
          child: ColoredBox(
            color: const Color(0xFF0B0F1A),
            child: _barBelow(layout, FluxerNewHomePage(
              source: model.source,
              bar: barModel,
              prefs: prefs,
              onItemSelected: (_) {},
              isScrolledToTop: ValueNotifier(true),
              model: model,
            )),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    return model;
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

  ScrollableState page(WidgetTester tester) => tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .firstWhere((state) => state.position.axis == Axis.vertical && state.position.maxScrollExtent > 200);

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
      expect(find.byType(FluxerHero), findsOneWidget);
      expect(find.byType(FluxerPosterStrip), findsOneWidget);
      await save(tester, '$name-0');
      if (layout == InterfaceLayout.phone && size.width > 700) {
        expect(tester.getBottomLeft(find.byType(FluxerHomeBar)).dy, lessThanOrEqualTo(size.height - 64));
      }
      final scroll = page(tester).position;
      final seen = <String>{};
      for (var i = 1; i < 14; i++) {
        seen.addAll(tester.widgetList<FluxerHomeTileView>(find.byType(FluxerHomeTileView)).map((tile) => '${tile.kind.name}:${tile.tile.id}'));
        final at = scroll.pixels;
        scroll.jumpTo((at + size.height * 0.75).clamp(0, scroll.maxScrollExtent));
        for (var frame = 0; frame < 10; frame++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(tester.takeException(), isNull);
        if (scroll.pixels == at) break;
        await save(tester, '$name-$i');
      }
      expect(seen, containsAll(['card:surprise', 'card:quiz', 'button:account', 'genre:Acción', 'topic:1']));
      // La barra no se va al bajar.
      expect(tester.getTopLeft(find.byType(FluxerHomeBar)).dy, closeTo(0, 1));
      await close(tester);
    });
  }

  testWidgets('en el móvil se pulsa una pestaña y quedan solo las series', (tester) async {
    final model = await pump(tester, const Size(390, 844), InterfaceLayout.phone, bar: false);
    expect(find.byType(FluxerHero), findsNothing);
    await tester.tap(find.descendant(of: find.byType(FluxerHomeBar), matching: find.text('Series')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(model.tab, FluxerHomeTab.series);
    expect(find.text('Fila sagas'), findsNothing);
    expect(tester.takeException(), isNull);
    await save(tester, 'movil-series');
    await close(tester);
  });

  testWidgets('con el mando se baja por todo, se vuelve y se elige la pestaña', (tester) async {
    final model = await pump(tester, const Size(960, 540), InterfaceLayout.tv);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    String focused() => FocusManager.instance.primaryFocus?.debugLabel ?? '';

    const order = ['hero', 'bar', 'resume', 'cards', 'tiles', 'genres', 'topics', 'mixed', 'sagas'];
    expect(focused(), 'FluxerNewHome hero');
    await save(tester, 'tele-mando-0');
    for (final (i, id) in order.indexed.skip(1)) {
      await press(LogicalKeyboardKey.arrowDown);
      expect(focused(), 'FluxerNewHome $id');
      if (i == 2) expect(tester.widgetList<FluxerWideCard>(find.byType(FluxerWideCard)).first.focused, isTrue);
      await save(tester, 'tele-mando-$i');
      final box = FocusManager.instance.primaryFocus!.rect;
      expect(box.top >= 0 && box.bottom <= 541, isTrue, reason: '$id: $box');
    }
    for (final id in order.reversed.skip(1)) {
      await press(LogicalKeyboardKey.arrowUp);
      expect(focused(), 'FluxerNewHome $id');
    }
    expect(page(tester).position.pixels, 0);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.select);
    expect(model.tab, FluxerHomeTab.movies);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
