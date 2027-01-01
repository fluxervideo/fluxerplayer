import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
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
import 'package:moonfin/data/repositories/item_mutation_repository.dart';
import 'package:moonfin/data/services/background_service.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/data/services/theme_music_service.dart';
import 'package:moonfin/data/viewmodels/media_bar_view_model.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_arrange.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_arrange_screen.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_gear.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_order_list.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_preview.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_bar.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_cards.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_hero.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_metrics.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_page.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_rows.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_tiles.dart';
import 'package:moonfin/fluxer/media_bar/fluxer_slider_view.dart';
import 'package:moonfin/fluxer/theme/fluxer_decoration.dart';
import 'package:moonfin/fluxer/topics/fluxer_topics.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/ui/screens/home/home_backdrop.dart';
import 'package:moonfin/ui/screens/home/home_row_source.dart';
import 'package:moonfin/ui/screensaver/screensaver_controller.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_navbar.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart' hide ImageType;
import 'package:shared_preferences/shared_preferences.dart';

class _Images extends Mock implements ImageApi {}

class _NoImages extends Fake implements ImageApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => '';
}

class _Playback extends Mock implements PlaybackManager {}

class _PlaybackState extends Mock implements PlayerState {}

class _Backdrops extends Mock implements BackgroundService {}

class _Mutations extends Mock implements ItemMutationRepository {}

class _Music extends Mock implements ThemeMusicService {}

class _Screensaver extends Mock implements ScreensaverController {}

class _Factory extends Mock implements MediaServerClientFactory {}

class _Client extends Mock implements MediaServerClient {}

class _Session extends Mock implements SessionRepository {}

class _Bar extends Mock with ChangeNotifier implements MediaBarViewModel {}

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
  Map<String, String> get serverNames => const {};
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

Map<String, dynamic> _hubRow(String key, String kind, {String? type, Map<String, dynamic>? style, bool remove = false, bool move = false}) => {
      'key': key,
      'kind': kind,
      'moonfin_type': type,
      'name': 'Hub $key',
      'style': style ?? <String, dynamic>{},
      'locks': {'remove': remove, 'move': move, 'style': false},
    };

/// Como lo manda el Hub.
Map<String, dynamic> _hub({String? hero}) => {
      'rows': [
        _hubRow('media-bar', 'moonfin', type: 'mediaBar', style: {'hero': ?hero}),
        _hubRow('resume', 'moonfin', type: 'resume'),
        _hubRow('recommended', 'recommended'),
        _hubRow('profile', 'profile', remove: true),
        _hubRow('play', 'play'),
        _hubRow('shortcuts', 'shortcuts'),
        _hubRow('genre-tiles', 'genres'),
        _hubRow('topics', 'topics'),
        _hubRow('mixed', 'list'),
        _hubRow('sagas', 'sagas'),
      ],
      'catalog': [_hubRow('extra', 'list')],
      'all_style': {'type': 'carousel'},
    };

String? _keyOf(HomeRow row) => row.id.startsWith('latest') ? 'latest' : row.id;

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
      final makd = FontLoader('ArchivoNarrow')..addFont(File('assets/fonts/ArchivoNarrow-Bold.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      await makd.load();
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
    FluxerHomeArrange.debugData = _hub();
  });

  tearDown(() async {
    FluxerHomeArrange.debugData = null;
    FluxerHomeArrange.debugSave = null;
    FluxerGaming.available = false;
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    PlatformDetection.setTvMode(false);
    await GetIt.instance.reset();
  });

  List<String> ids(FluxerNewHomeModel model, {bool sideBySide = false}) =>
      [for (final section in model.sections(sideBySide: sideBySide)) section.id];

  test('las filas van en el orden del Hub', () async {
    final base = _Base(_some());
    final model = FluxerNewHomeModel(base)
      ..keyOf = _keyOf
      ..genres = [(key: 'g', name: 'Drama', image: null, route: () => '/g')];
    addTearDown(model.dispose);
    expect(ids(model), ['media-bar', 'resume', 'profile', 'play', 'shortcuts', 'genre-tiles', 'mixed', 'sagas']);
    await model.loadMore(base.rows[1]);
    await model.loadMore(base.rows[0]);
    expect(base.loaded, [1]);
    FluxerHomeArrange.debugData = {
      'rows': [_hubRow('sagas', 'sagas'), _hubRow('play', 'play'), _hubRow('media-bar', 'moonfin', type: 'mediaBar'), _hubRow('resume', 'moonfin', type: 'resume')],
    };
    // Lo que no sale en el Hub, al final.
    expect(ids(model), ['sagas', 'play', 'media-bar', 'resume', 'mixed']);
  });

  test('sin datos del Hub salen las filas cargadas', () {
    FluxerHomeArrange.debugData = null;
    final model = FluxerNewHomeModel(_Base(_some()))..keyOf = _keyOf;
    addTearDown(model.dispose);
    expect(ids(model), ['hero', 'resume', 'mixed', 'sagas']);
  });

  test('lo añadido por biblioteca va junto, como una sola fila', () {
    final data = _hub();
    (data['rows'] as List).insert(1, _hubRow('latest', 'moonfin', type: 'latestMedia'));
    FluxerHomeArrange.debugData = data;
    final model = FluxerNewHomeModel(_Base([
      _row('latest-1', ['Movie'], type: HomeRowType.latestMedia),
      ..._some(),
      _row('latest-2', ['Series'], type: HomeRowType.latestMedia),
    ]))..keyOf = _keyOf;
    addTearDown(model.dispose);
    expect(ids(model).take(4), ['media-bar', 'latest-1', 'latest-2', 'resume']);
    final draft = FluxerHomeDraft(data, FluxerHomeArrange.order(data));
    addTearDown(draft.dispose);
    expect(draft.rows.where((unit) => unit.key == 'latest'), hasLength(1));
  });

  test('con pocos a medias, lo recomendado va en la misma línea si es la siguiente', () {
    final model = FluxerNewHomeModel(_Base(_some()))
      ..keyOf = _keyOf
      ..recommended = _row('rec', ['Movie', 'Series']);
    addTearDown(model.dispose);
    expect(model.sections(sideBySide: true)[1].rows.map((row) => row.id), ['resume', 'rec']);
    expect(ids(model).take(3), ['media-bar', 'resume', 'recommended']);
    final rows = [...FluxerHomeArrange.debugData!['rows'] as List];
    rows.insert(5, rows.removeAt(2));
    FluxerHomeArrange.debugData = {'rows': rows};
    expect(ids(model, sideBySide: true).take(5), ['media-bar', 'resume', 'profile', 'play', 'shortcuts']);
  });

  group('ordenar', () {
    late FluxerHomeDraft draft;
    List<String> keys() => [for (final unit in draft.rows) unit.key];
    setUp(() => draft = FluxerHomeDraft(_hub(), FluxerHomeArrange.order(_hub())));
    tearDown(() => draft.dispose());

    test('una oculta sigue en su sitio y se recupera', () {
      final before = keys();
      draft.hide('play');
      expect(keys(), before);
      expect(draft.shown.map((unit) => unit.key), isNot(contains('play')));
      expect([for (final row in draft.body()['rows'] as List) row['key']], isNot(contains('play')));
      draft.show('play');
      expect(keys(), before);
      expect(draft.changed, isFalse);
      // Avatar y logros no se puede quitar.
      draft.hide('profile');
      expect(draft.isHidden('profile'), isFalse);
    });

    test('mover, deshacer y soltar sin guardar', () {
      final before = keys();
      draft.move('sagas', 0);
      expect(keys().first, 'sagas');
      draft.undo();
      expect(keys(), before);
      draft
        ..beginMove()
        ..move('resume', 4)
        ..move('resume', 6)
        ..endMove(cancel: true);
      expect(keys(), before);
      draft
        ..beginMove()
        ..move('resume', 4)
        ..move('resume', 6)
        ..endMove()
        ..undo();
      expect(keys(), before);
    });

    test('las fijas no se mueven de su sitio', () {
      final data = {
        'rows': [_hubRow('a', 'list'), _hubRow('fija', 'ad', move: true), _hubRow('b', 'list'), _hubRow('c', 'list')],
      };
      final draft = FluxerHomeDraft(data, FluxerHomeArrange.order(data));
      addTearDown(draft.dispose);
      draft.move('a', 1);
      expect([for (final unit in draft.rows) unit.key], ['b', 'fija', 'a', 'c']);
      draft.move('c', 0);
      expect([for (final unit in draft.rows) unit.key], ['c', 'fija', 'b', 'a']);
      draft.move('fija', 3);
      expect(draft.rows[1].key, 'fija');
    });

    test('el estilo de cada fila se manda al Hub', () {
      draft.setStyle('mixed', {'type': 'carousel'});
      draft.setStyle('media-bar', {'hero': 'makd'});
      final rows = {for (final row in draft.body()['rows'] as List) row['key']: row['style']};
      expect(rows['mixed'], {'type': 'carousel'});
      expect(rows['media-bar'], {'hero': 'makd'});
      expect(rows['sagas'], isNull);
    });
  });

  test('las pestañas dejan solo lo suyo', () {
    final base = _Base(_some());
    final model = FluxerNewHomeModel(base)
      ..keyOf = _keyOf
      ..tab = FluxerHomeTab.series;
    addTearDown(model.dispose);
    expect(ids(model), ['media-bar', 'resume', 'mixed']);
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
  final selected = <AggregatedItem?>[];
  final backdrop = ValueNotifier<String?>(null);

  late _Bar barModel;

  Future<FluxerNewHomeModel> pump(WidgetTester tester, Size size, InterfaceLayout layout, {bool bar = true, bool loading = false}) async {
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
    barModel = _Bar();
    when(() => barModel.ratingsFor(any())).thenReturn(const {});
    when(() => barModel.ensureGalleryDetail(any())).thenAnswer((_) async {});
    when(() => barModel.ensureRatings(any())).thenAnswer((_) async {});
    final featured = [
      if (bar)
        for (var i = 0; i < 12; i++)
          MediaBarSlideItem(itemId: '$i', serverId: 's', title: 'Destacado $i', overview: 'Resumen. ' * 20, year: 2024, genres: const ['Drama']),
    ];
    when(() => barModel.state).thenReturn(loading ? MediaBarLoading() : MediaBarReady(featured));
    when(() => barModel.items).thenReturn(loading ? const [] : featured);
    final getIt = GetIt.instance;
    getIt.registerSingleton<PlaybackManager>(playback);
    getIt.registerSingleton<PlaybackArbiter>(PlaybackArbiter());
    getIt.registerSingleton<ThemeMusicService>(_Music());
    getIt.registerSingleton<BackgroundService>(_Backdrops());
    getIt.registerSingleton<ItemMutationRepository>(_Mutations());
    final factory = _Factory();
    final client = _Client();
    when(() => client.imageApi).thenReturn(_NoImages());
    when(factory.getActiveClient).thenReturn(client);
    getIt.registerSingleton<MediaServerClient>(client);
    getIt.registerSingleton<MediaServerClientFactory>(factory);
    getIt.registerSingleton<ScreensaverController>(screensaver);

    final model = FluxerNewHomeModel(_Base([
      _row('resume', ['Movie', 'Episode'], type: HomeRowType.resume),
      _row('mixed', List.generate(14, (i) => i.isEven ? 'Movie' : 'Series')),
      _row('sagas', List.filled(5, 'BoxSet')),
    ]))
      ..keyOf = _keyOf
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
    await tester.pumpWidget(RepaintBoundary(key: shot, child: MaterialApp(
      locale: const Locale('es'),
      theme: ThemeData.dark(),
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox.expand(
          child: ColoredBox(
            color: const Color(0xFF0B0F1A),
            child: _barBelow(layout, FluxerNewHomePage(
              source: model.source,
              bar: barModel,
              prefs: prefs,
              onItemSelected: selected.add,
              backdropUrl: backdrop,
              isScrolledToTop: ValueNotifier(true),
              model: model,
            )),
          ),
        ),
      ),
    )));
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
      expect(seen, containsAll(['me:me', 'card:achievements', 'card:surprise', 'card:quiz', 'button:account', 'genre:Acción', 'topic:1']));
      // La barra no se va al bajar.
      expect(tester.getTopLeft(find.byType(FluxerHomeBar)).dy, closeTo(0, 1));
      await close(tester);
    });
  }

  testWidgets('en una pantalla muy ancha se ven más tarjetas, no más grandes; en la tele, como siempre', (tester) async {
    FluxerHomeMetrics? m;
    Future<FluxerHomeMetrics> of(Size size, InterfaceLayout layout, PosterSize poster) async {
      PlatformDetection.setInterfaceLayout(layout);
      PlatformDetection.setTvMode(layout == InterfaceLayout.tv);
      await prefs.set(UserPreferences.posterSize, poster);
      await tester.pumpWidget(Builder(key: UniqueKey(), builder: (context) {
        m = FluxerHomeMetrics.of(context, size, prefs);
        return const SizedBox();
      }));
      return m!;
    }

    const desktop = InterfaceLayout.desktop;
    expect((await of(const Size(2560, 1080), desktop, PosterSize.extraLarge)).posterHeight, closeTo(348, 1));
    expect(m!.adWidth, closeTo(1901, 1));
    expect((await of(const Size(2560, 1080), desktop, PosterSize.grandparents)).posterHeight, closeTo(497, 1));
    expect((await of(const Size(1920, 1080), desktop, PosterSize.extraLarge)).posterHeight, closeTo(322, 1));
    expect((await of(const Size(960, 540), InterfaceLayout.tv, PosterSize.extraLarge)).posterHeight, closeTo(220.5, 1));
    expect((await of(const Size(390, 844), InterfaceLayout.phone, PosterSize.extraLarge)).posterHeight, closeTo(239.4, 1));
    await prefs.set(UserPreferences.posterSize, PosterSize.medium);
  });

  for (final name in ['escritorio', 'movil', 'tele']) {
    testWidgets('la rueda abre su menú en $name y el tamaño cambia sin cerrarlo', (tester) async {
      final (size, layout) = sizes[name]!;
      await prefs.set(UserPreferences.posterSize, PosterSize.medium);
      await pump(tester, size, layout);
      double card() => tester.getSize(find.byType(FluxerPosterStrip)).height;
      await tester.tap(find.descendant(of: find.byType(FluxerHomeBar), matching: find.byIcon(Icons.settings_outlined)));
      await tester.pump(const Duration(milliseconds: 400));
      final menu = find.byType(FluxerHomeGear);
      expect(menu, findsOneWidget);
      final rect = tester.getRect(menu);
      expect(rect.left >= 0 && rect.top >= 0 && rect.right <= size.width && rect.bottom <= size.height, isTrue);
      expect(find.text('Mostrar ajustes'), findsOneWidget);
      expect(find.text('Mediano'), findsOneWidget);
      await save(tester, 'rueda-$name');
      expect(card(), greaterThan(0));
      await tester.tap(find.byTooltip('Muy grande'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(prefs.get(UserPreferences.posterSize), PosterSize.extraLarge);
      expect(menu, findsOneWidget);
      expect(find.text('Muy grande'), findsOneWidget);
      await save(tester, 'rueda-$name-grande');
      expect(tester.takeException(), isNull);
      await prefs.set(UserPreferences.posterSize, PosterSize.medium);
      await close(tester);
    });
  }

  for (final MapEntry(key: name, value: (size, layout)) in sizes.entries) {
    testWidgets('las apaisadas siguen el tamaño elegido y caben en $name', (tester) async {
      addTearDown(() => prefs.set(UserPreferences.posterSize, PosterSize.medium));
      await prefs.set(UserPreferences.posterSize, PosterSize.small);
      await pump(tester, size, layout, bar: false);
      var last = 0.0;
      for (final poster in PosterSize.values) {
        await prefs.set(UserPreferences.posterSize, poster);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        final width = tester.widget<FluxerWideCard>(find.byType(FluxerWideCard).first).width;
        expect(width, lessThan(size.width));
        // «Extragrande» solo es más que «Muy grande» en el ordenador.
        if (poster == PosterSize.grandparents && layout != InterfaceLayout.desktop) {
          expect(width, last);
        } else {
          expect(width, name == 'movil-pequeno' ? greaterThanOrEqualTo(last) : greaterThan(last));
        }
        last = width;
        await save(tester, 'apaisadas-$name-${poster.name}');
      }
      await close(tester);
    });
  }

  testWidgets('botón derecho en el título de una fila: ordenar Inicio o el tamaño', (tester) async {
    await pump(tester, const Size(1600, 900), InterfaceLayout.desktop);
    await tester.tap(find.text('Continuar viendo'), buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FluxerHomeArrangeScreen), findsNothing);
    expect(find.byType(FluxerHomeGear), findsOneWidget);
    expect(find.text('Mostrar ajustes'), findsNothing);
    await save(tester, 'fila-escritorio');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(FluxerHomeArrangeScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('en el menú de la rueda empieza elegido «Mostrar ajustes»: otro OK los abre', (tester) async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.desktop);
    FluxerGearChoice? picked;
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        page = context;
        return const Scaffold(body: SizedBox.expand());
      }),
    ));
    for (final (moves, wanted) in [(0, FluxerGearChoice.settings), (1, FluxerGearChoice.arrange)]) {
      unawaited(pickFluxerHomeGear(page, edit: true).then((value) => picked = value));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < moves; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, wanted);
      expect(find.byType(FluxerHomeGear), findsNothing);
    }
  });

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

  testWidgets('el foco empieza en los destacados o, sin ellos, en la primera línea; nunca en la barra', (tester) async {
    String focused() => FocusManager.instance.primaryFocus?.debugLabel ?? '';
    await pump(tester, const Size(960, 540), InterfaceLayout.tv, bar: false);
    expect(focused(), 'FluxerNewHome resume');
    expect(page(tester).position.pixels, 0);
    await close(tester);
  });

  for (final touched in [false, true]) {
    testWidgets('los destacados llegan tarde: ${touched ? 'ya se ha tocado algo y no se mueve' : 'el foco va a ellos'}', (tester) async {
      String focused() => FocusManager.instance.primaryFocus?.debugLabel ?? '';
      await pump(tester, const Size(960, 540), InterfaceLayout.tv, loading: true);
      Color barColor() => tester.widget<FluxerHomeBar>(find.byType(FluxerHomeBar)).focusColor;
      expect(focused(), 'FluxerNewHome bar');
      expect(barColor(), Colors.transparent);
      if (touched) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(barColor(), isNot(Colors.transparent));
      }
      final items = [const MediaBarSlideItem(itemId: '1', serverId: 's', title: 'Uno')];
      when(() => barModel.state).thenReturn(MediaBarReady(items));
      when(() => barModel.items).thenReturn(items);
      barModel.notifyListeners();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(focused(), touched ? 'FluxerNewHome bar' : 'FluxerNewHome hero');
      await close(tester);
    });
  }

  testWidgets('al cerrar algo abierto desde el menú lateral, el foco se queda en el menú', (tester) async {
    await pump(tester, const Size(960, 540), InterfaceLayout.tv);
    final state = tester.state<FluxerNewHomePageState>(find.byType(FluxerNewHomePage));
    final menu = FocusScopeNode(debugLabel: 'menu');
    final settings = FocusNode(debugLabel: 'ajustes');
    addTearDown(settings.dispose);
    addTearDown(menu.dispose);
    final entry = OverlayEntry(
      builder: (_) => FocusScope(node: menu, child: Focus(focusNode: settings, child: const SizedBox())),
    );
    Overlay.of(state.context).insert(entry);
    await tester.pump();
    settings.requestFocus();
    await tester.pump();
    NavigationLayout.chromeFocusRoots.add(menu);
    addTearDown(() => NavigationLayout.chromeFocusRoots.remove(menu));
    state.onReturn();
    await tester.pump();
    await tester.pump();
    expect(settings.hasPrimaryFocus, isTrue);
    // Fuera del menú, algo del inicio lo coge.
    NavigationLayout.chromeFocusRoots.remove(menu);
    state.onReturn();
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, startsWith('FluxerNewHome'));
    entry.remove();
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

    const order = ['hero', 'bar', 'resume', 'profile', 'play', 'shortcuts', 'genre-tiles', 'topics', 'mixed', 'sagas'];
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

  // ── Ordenar, en pantalla ───────────────────────────────────────────────────

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  List<String> listed(WidgetTester tester) =>
      [for (final unit in tester.widget<FluxerHomeOrderList>(find.byType(FluxerHomeOrderList)).draft.rows) unit.key];

  Finder inList(String text) => find.descendant(of: find.byType(FluxerHomeOrderList), matching: find.text(text));

  for (final name in ['escritorio', 'movil', 'tele']) {
    testWidgets('ordenar: se abre con la vista previa en $name', (tester) async {
      final (size, layout) = sizes[name]!;
      await pump(tester, size, layout);
      final state = tester.state<FluxerNewHomePageState>(find.byType(FluxerNewHomePage));
      unawaited(state.arrange('mixed'));
      await settle(tester);
      expect(find.byType(FluxerHomeArrangeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await save(tester, 'ordenar-$name');
      await close(tester);
    });
  }

  testWidgets('ordenar en el móvil: dejar pulsado el título, arrastrar, ocultar, mostrar y guardar', (tester) async {
    Map<String, dynamic>? sent;
    FluxerHomeArrange.debugSave = (body) async => sent = body;
    await pump(tester, const Size(390, 844), InterfaceLayout.phone);
    // El título de la fila, no la pestaña de la barra.
    final rows = find.byWidget(page(tester).widget);
    final title = find.byWidgetPredicate((w) => w is Text && w.data == 'Géneros' && (w.style?.fontSize ?? 0) > 16);
    await tester.scrollUntilVisible(title, 200, scrollable: rows);
    await settle(tester);
    await tester.longPress(title);
    await settle(tester);
    // Primero se pregunta: ordenar o el tamaño.
    expect(find.text('Tamaño de tarjeta'), findsOneWidget);
    expect(find.text('Mostrar ajustes'), findsNothing);
    await save(tester, 'fila-movil');
    await tester.tap(find.text('Ordenar Inicio'));
    await settle(tester);
    expect(find.byType(FluxerHomeArrangeScreen), findsOneWidget);
    final before = listed(tester);
    final handle = find.descendant(of: find.byKey(const ValueKey('genre-tiles')), matching: find.byIcon(Icons.drag_handle_rounded)).last;
    final finger = await tester.startGesture(tester.getCenter(handle));
    for (var i = 0; i < 12; i++) {
      await finger.moveBy(const Offset(0, -12));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await save(tester, 'ordenar-movil-arrastrando');
    await finger.up();
    await settle(tester);
    expect(listed(tester).indexOf('genre-tiles'), lessThan(before.indexOf('genre-tiles')));
    final play = find.descendant(of: find.byType(FluxerHomeOrderList), matching: find.byKey(const ValueKey('play')));
    await tester.tap(find.descendant(of: play, matching: find.byIcon(Icons.visibility_outlined)));
    await settle(tester);
    expect(inList('Hub play'), findsOneWidget);
    await save(tester, 'ordenar-movil-oculta');
    await tester.tap(find.descendant(of: play, matching: find.byIcon(Icons.visibility_off_outlined)));
    await settle(tester);
    await tester.tap(find.text('Guardar'));
    await settle(tester);
    expect(find.byType(FluxerHomeArrangeScreen), findsNothing);
    final keys = [for (final row in sent!['rows'] as List) row['key']];
    expect(keys, contains('play'));
    expect(keys.indexOf('genre-tiles'), lessThan(before.indexOf('genre-tiles')));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('ordenar en el móvil: la vista previa, arriba; el botón la pone al lado y se recuerda', (tester) async {
    await pump(tester, const Size(390, 844), InterfaceLayout.phone);
    Future<void> open() async {
      unawaited(tester.state<FluxerNewHomePageState>(find.byType(FluxerNewHomePage).first).arrange('mixed'));
      await settle(tester);
    }

    Finder preview() => find.descendant(of: find.byType(FluxerHomeArrangeScreen), matching: find.byType(FluxerNewHomePage));
    Rect list() => tester.getRect(find.byType(FluxerHomeOrderList));
    await open();
    expect(tester.getRect(preview()).bottom, lessThan(list().top));
    expect(tester.getRect(preview()).width, greaterThan(370));
    await save(tester, 'ordenar-movil-arriba');
    await tester.tap(find.byTooltip('Vista previa al lado'));
    await settle(tester);
    expect(tester.getRect(preview()).left, greaterThan(list().right));
    await save(tester, 'ordenar-movil-lado');
    await tester.tap(find.byTooltip('Cancelar'));
    await settle(tester);
    await open();
    expect(tester.getRect(preview()).left, greaterThan(list().right));
    await tester.tap(find.byTooltip('Vista previa arriba'));
    await settle(tester);
    expect(tester.getRect(preview()).bottom, lessThan(list().top));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('ordenar con el mando: OK coge y suelta, a la derecha el ojo, y Atrás pregunta', (tester) async {
    await pump(tester, const Size(960, 540), InterfaceLayout.tv);
    unawaited(tester.state<FluxerNewHomePageState>(find.byType(FluxerNewHomePage)).arrange('play'));
    await settle(tester);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await settle(tester);
    }

    final before = listed(tester);
    await press(LogicalKeyboardKey.select);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowUp);
    await save(tester, 'ordenar-tele-cogida');
    await press(LogicalKeyboardKey.select);
    expect(listed(tester).indexOf('play'), before.indexOf('play') - 2);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.select);
    expect(tester.widget<FluxerHomeOrderList>(find.byType(FluxerHomeOrderList)).draft.isHidden('play'), isTrue);
    await press(LogicalKeyboardKey.select);
    expect(tester.widget<FluxerHomeOrderList>(find.byType(FluxerHomeOrderList)).draft.isHidden('play'), isFalse);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Descartar'), findsOneWidget);
    await tester.tap(find.text('Descartar'));
    await settle(tester);
    expect(find.byType(FluxerHomeArrangeScreen), findsNothing);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('si no se puede guardar, avisa y no se pierde', (tester) async {
    FluxerHomeArrange.debugSave = (body) async => null;
    await pump(tester, const Size(1600, 900), InterfaceLayout.desktop);
    unawaited(tester.state<FluxerNewHomePageState>(find.byType(FluxerNewHomePage)).arrange());
    await settle(tester);
    tester.widget<FluxerHomeOrderList>(find.byType(FluxerHomeOrderList)).draft.move('sagas', 0);
    await settle(tester);
    await tester.tap(find.text('Guardar'));
    await settle(tester);
    expect(find.byType(FluxerHomeArrangeScreen), findsOneWidget);
    expect(find.text('No se ha podido guardar. Prueba otra vez.'), findsOneWidget);
    expect(listed(tester).first, 'sagas');
    await close(tester);
  });

  for (final name in ['escritorio', 'movil', 'tele']) {
    testWidgets('cada estilo de destacados en $name, arriba y más abajo', (tester) async {
      final (size, layout) = sizes[name]!;
      Map<String, dynamic> hub(String mode, bool first) {
        final data = _hub(hero: mode);
        final rows = data['rows'] as List;
        if (!first) rows.insert(1, rows.removeAt(0));
        return data;
      }

      // Las imágenes se quedan cargando.
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, (_) => Completer<Object?>().future);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null));
      await pump(tester, size, layout);
      final model = tester.widget<FluxerNewHomePage>(find.byType(FluxerNewHomePage)).model!;
      for (final mode in FluxerHomeArrange.heroModes) {
        for (final first in [true, false]) {
          FluxerHomeArrange.debugData = hub(mode, first);
          expect(FluxerHomeArrange.barMode, mode == 'showcase' ? isNull : mode);
          (model.source as _Base).set([...model.source.rows]);
          await settle(tester);
          expect(tester.takeException(), isNull, reason: '$mode $first');
          expect(find.byType(FluxerHero), mode == 'showcase' ? findsOneWidget : findsNothing);
          if (first && layout != InterfaceLayout.phone && const {'fluxer', 'moonfin', 'makd', 'bookshelf', 'gallery'}.contains(mode)) {
            expect(tester.getRect(find.byKey(ValueKey('hero-$mode'))), rectMoreOrLessEquals(Offset.zero & size, epsilon: 0.5), reason: mode);
            // Los adornos, sobre la imagen; la barra, por delante de todo.
            final adornments = find.byType(FluxerDecorationLayer);
            expect(adornments, findsOneWidget);
            expect((tester.widget(find.ancestor(of: adornments, matching: find.byType(Stack)).first) as Stack).children.first.key, ValueKey('hero-$mode'));
            expect(find.text('Películas').hitTestable(), findsOneWidget);
          }
          if (first) await save(tester, 'destacados-$mode-$name');
        }
      }
      await close(tester);
    });
  }

  test('la vista previa sale solo si se ha elegido', () {
    final preview = FluxerHomePreview(prefs, isActive: () => true);
    addTearDown(preview.dispose);
    final movie = _row('x', ['Movie']).items.single;
    expect(preview.supports(movie), isFalse);
    unawaited(prefs.set(UserPreferences.episodePreviewEnabled, true));
    expect(preview.supports(movie), isTrue);
    expect(preview.supports(_row('x', ['BoxSet']).items.single), isFalse);
  });

  testWidgets('la vista previa que no arranca deja la imagen y la música', (tester) async {
    await prefs.set(UserPreferences.episodePreviewEnabled, true);
    final (size, layout) = sizes['tele']!;
    await pump(tester, size, layout);
    final music = GetIt.instance<ThemeMusicService>();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    verifyNever(() => music.setExternalAudioActive(true));
    await tester.pump(const Duration(milliseconds: 1300));
    await settle(tester);
    verifyInOrder([() => music.setExternalAudioActive(true), () => music.setExternalAudioActive(false)]);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('el fondo es el del título elegido y se va en los botones', (tester) async {
    final (size, layout) = sizes['tele']!;
    selected.clear();
    backdrop.value = null;
    await pump(tester, size, layout);
    expect(find.byType(HomeBackdrop), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await settle(tester);
    expect(selected.last?.id, 'resume-0');
    expect(find.byType(HomeBackdrop), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await settle(tester);
    expect(selected.last, isNull);
    await prefs.set(UserPreferences.homeBackdropEnabled, false);
    await settle(tester);
    expect(find.byType(HomeBackdrop), findsNothing);
    await close(tester);
  });

  testWidgets('nota, progreso, pendientes y descripción, según Ajustes', (tester) async {
    final (size, layout) = sizes['escritorio']!;
    FluxerHomeArrange.debugData = {
      'rows': [_hubRow('resume', 'moonfin', type: 'resume'), _hubRow('recommended', 'recommended'), _hubRow('mixed', 'list')],
    };
    final model = await pump(tester, size, layout);
    AggregatedItem item(String id, String type, Map<String, dynamic> data) =>
        AggregatedItem(id: id, serverId: 's', rawData: {'Name': id, 'Type': type, ...data});
    final base = model.source as _Base;
    model.recommended = HomeRow(id: 'rec', title: 'Rec', rowType: HomeRowType.pluginDynamic, items: [
      item('nota', 'Movie', {'CommunityRating': 7.84, 'ProductionYear': 2024}),
    ]);
    base.set([
      HomeRow(id: 'resume', title: 'Seguir', rowType: HomeRowType.resume, items: [
        item('medias', 'Movie', {
          'RunTimeTicks': 72000000000,
          'UserData': {'PlaybackPositionTicks': 36000000000, 'PlayedPercentage': 50.0},
        }),
      ]),
      HomeRow(id: 'mixed', title: 'Mezcla', rowType: HomeRowType.pluginDynamic, items: [
        item('serie', 'Series', {'UserData': {'UnplayedItemCount': 7}}),
      ]),
    ]);
    await settle(tester);
    expect(find.textContaining('7,8'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    await prefs.set(UserPreferences.hideHomeWatchProgress, true);
    await prefs.set(UserPreferences.hideHomeUnwatchedCount, true);
    await prefs.set(UserPreferences.homeRowsEnabledRatings, 'imdb');
    await settle(tester);
    expect(find.textContaining('7,8'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('7'), findsNothing);
    await close(tester);
  });

  for (final kind in ['modern', 'carousel']) {
    for (final name in ['escritorio', 'movil', 'tele']) {
      testWidgets('fila $kind en $name', (tester) async {
        final (size, layout) = sizes[name]!;
        FluxerHomeArrange.debugData = {
          'rows': [_hubRow('mixed', 'list', style: {'type': kind}), _hubRow('resume', 'moonfin', type: 'resume', style: {'type': kind}), _hubRow('sagas', 'sagas')],
        };
        await pump(tester, size, layout);
        if (layout == InterfaceLayout.phone) {
          await tester.tap(find.text('Movie 0').first);
        } else if (layout == InterfaceLayout.tv) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        }
        await settle(tester);
        expect(tester.takeException(), isNull);
        if (layout != InterfaceLayout.desktop) expect(find.byType(FluxerWideCard), findsWidgets);
        await save(tester, 'fila-$kind-$name');
        await close(tester);
      });
    }
  }
}
