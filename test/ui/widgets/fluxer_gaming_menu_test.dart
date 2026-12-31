import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/models/user.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/data/models/aggregated_library.dart';
import 'package:moonfin/data/repositories/user_views_repository.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/fluxer/gaming/fluxer_avatars_screen.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming_menu.dart';
import 'package:moonfin/fluxer/gaming/fluxer_menu_lists.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_home.dart';
import 'package:moonfin/fluxer/hub/fluxer_servers.dart';
import 'package:moonfin/ui/widgets/marquee_text.dart';
import 'package:moonfin/fluxer/gaming/fluxer_rewards.dart';
import 'package:moonfin/fluxer/gaming/fluxer_rewards_screen.dart';
import 'package:moonfin/fluxer/gaming/fluxer_rewards_summary_screen.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/fluxer/widgets/fluxer_sidebar_user_tags.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/seerr_preferences.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/navigation/route_lifecycle_observer.dart';
import 'package:moonfin/ui/widgets/left_sidebar.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/ui/widgets/overlay_sheet.dart';
import 'package:moonfin/util/game_library.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:playback_core/playback_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUserRepository extends Fake implements UserRepository {
  @override
  User? get currentUser => null;
  @override
  Stream<User?> get currentUserStream => const Stream.empty();
}

class _FakeUserViewsRepository extends ChangeNotifier
    implements UserViewsRepository {
  @override
  Future<List<AggregatedLibrary>> getUserViews() async => _libraries;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePluginSyncService extends ChangeNotifier
    implements PluginSyncService {
  @override
  bool get seerrAvailable => false;

  @override
  bool get seerrEntryAvailable => false;

  @override
  bool get calendarAvailable => false;

  @override
  String get currentDeviceProfile => 'desktop';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSessionRepository extends Fake implements SessionRepository {
  @override
  String? get activeUserId => 'u1';
  @override
  String? get activeServerId => 's1';
}

class _FakeGameLibraryRegistry extends Fake implements GameLibraryRegistry {
  @override
  bool get loaded => false;
  @override
  Future<void> refresh() async {}
}

class _FakePlaybackManager extends Fake implements PlaybackManager {
  @override
  final PlayerState state = PlayerState();
  @override
  final QueueService queueService = QueueService();
}

class _FakeClientFactory extends Fake implements MediaServerClientFactory {}

final _libraries = [for (var i = 0; i < 20; i++) AggregatedLibrary(id: '$i', name: 'Lib $i', collectionType: 'movies', serverId: 's1')];


final _boundary = GlobalKey();
final _shots = Platform.environment['FLUXER_SHOTS'];

Widget _host(Widget chrome) {
  final router = GoRouter(
    initialLocation: '/home',
    observers: [routeLifecycleObserver],
    routes: [
      GoRoute(path: FluxerRewardsSummaryScreen.route, builder: (_, _) => const Scaffold(body: Text('resumen abierto'))),
      GoRoute(path: '/library/:id', builder: (_, _) => const Scaffold(body: Text('biblioteca abierta'))),
      GoRoute(path: '/home', builder: (_, _) => Scaffold(backgroundColor: const Color(0xFF04102A), body: chrome))],
  );
  return RepaintBoundary(
    key: _boundary,
    child: MaterialApp.router(
      key: UniqueKey(),
      theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
      locale: const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  );
}

Future<void> _loadFonts() async {
  if (_shots == null) return;
  final symbols = Directory('${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev')
      .listSync()
      .firstWhere((d) => d.path.contains('/material_symbols_icons-'))
      .path;
  for (final (family, path) in [
    ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
    ('MaterialIcons', '/home/devilgaia/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ('packages/material_symbols_icons/MaterialSymbolsRounded', '$symbols/lib/fonts/MaterialSymbolsRounded.ttf'),
  ]) {
    if (!File(path).existsSync()) continue;
    await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump(const Duration(milliseconds: 100));
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

FocusNode _focusOf(WidgetTester tester, Key key) => tester
    .widget<Focus>(find.descendant(of: find.byKey(key), matching: find.byType(Focus)).first)
    .focusNode!;

void main() {
  setUp(() async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.tv);
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    FluxerGaming.available = true;
    final getIt = GetIt.instance;
    getIt.registerSingleton<PreferenceStore>(store);
    getIt.registerSingleton<UserPreferences>(prefs);
    getIt.registerSingleton<SessionRepository>(_FakeSessionRepository());
    getIt.registerSingleton<UserRepository>(_FakeUserRepository());
    getIt.registerSingleton<UserViewsRepository>(_FakeUserViewsRepository());
    getIt.registerSingleton<PluginSyncService>(_FakePluginSyncService());
    getIt.registerSingleton<SeerrPreferences>(SeerrPreferences(store, _FakeSessionRepository()));
    getIt.registerSingleton<GameLibraryRegistry>(_FakeGameLibraryRegistry());
    getIt.registerSingleton<PlaybackManager>(_FakePlaybackManager());
    getIt.registerSingleton<MediaServerClientFactory>(_FakeClientFactory());
  });
  tearDown(() async {
    NavigationLayout.chromeFocusRoots.clear();
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    await GetIt.instance.reset();
  });

  testWidgets('el grupo del cliente sale aunque llegue después', (tester) async {
    FluxerHubClient.groups.value = const {};
    addTearDown(() => FluxerHubClient.groups.value = const {});
    await tester.pumpWidget(_host(const FluxerSidebarUserTags(userId: 'u1')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Miembro'), findsNothing);
    FluxerHubClient.groups.value = {'s1:u1': 'Miembro'};
    await tester.pump();
    expect(find.text('Miembro'), findsOneWidget);
  });

  for (final (layout, size) in [
    (InterfaceLayout.tv, const Size(960, 540)),
    (InterfaceLayout.desktop, const Size(1600, 900)),
  ]) {
    testWidgets('el menú se recorre con el mando y sus submenús se deslizan (${layout.name})', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FluxerQuiz.available.value = {'s1:u1'};
      addTearDown(() => FluxerQuiz.available.value = const {});
      await tester.runAsync(_loadFonts);
      await tester.pumpWidget(_host(const LeftSidebar()));
      await tester.pump(const Duration(seconds: 1));
      await _shot(tester, 'menu_closed_${layout.name}');
      _focusOf(tester, const ValueKey('sidebar-home')).requestFocus();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
      }

      const down = LogicalKeyboardKey.arrowDown, up = LogicalKeyboardKey.arrowUp;
      const left = LogicalKeyboardKey.arrowLeft, right = LogicalKeyboardKey.arrowRight;
      expect(focused(), 'LeftSidebarHome');
      await _shot(tester, 'menu_${layout.name}');
      await press(up);
      expect(focused(), 'LeftSidebarProfile');
      await press(down);
      await press(down);
      expect(focused(), 'FluxerMenuSearch');
      await press(right);
      expect(focused(), 'FluxerMenuFavorites');
      await press(left);
      expect(focused(), 'FluxerMenuSearch');
      await press(down);
      expect(focused(), 'FluxerMenuLibraries');
      await press(LogicalKeyboardKey.enter);
      expect(focused(), 'FluxerMenuFirst');
      expect(find.text('Lib 0'), findsOneWidget);
      await _shot(tester, 'menu_libraries_${layout.name}');
      await press(left);
      expect(focused(), 'FluxerMenuLibraries');

      for (var i = 0; i < 8 && focused() != 'FluxerMenuAchievements'; i++) {
        await press(down);
      }
      expect(focused(), 'FluxerMenuAchievements');
      await press(LogicalKeyboardKey.enter);
      expect(focused(), 'FluxerMenuFirst');
      await _shot(tester, 'menu_achievements_${layout.name}');
      await press(down);
      expect(focused(), 'FluxerMenuSummary');
      await press(right);
      expect(focused(), 'FluxerMenuRewards');
      await press(down);
      await press(up);
      expect(focused(), 'FluxerMenuSummary');
      await press(up);
      await press(up);
      expect(focused(), 'LeftSidebarHome');
      await press(LogicalKeyboardKey.enter);
      expect(focused(), 'FluxerMenuAchievements');

      for (var i = 0; i < 8 && focused() != 'FluxerMenuAccount'; i++) {
        await press(down);
      }
      await press(LogicalKeyboardKey.enter);
      expect(focused(), 'FluxerMenuFirst');
      await _shot(tester, 'menu_account_${layout.name}');
      await press(left);
      expect(focused(), 'FluxerMenuAccount');
      for (var i = 0; i < 4 && focused() != 'LeftSidebarSettings'; i++) {
        await press(down);
      }
      expect(focused(), 'LeftSidebarSettings');
      await _shot(tester, 'menu_end_${layout.name}');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(layout == InterfaceLayout.tv ? TargetPlatform.android : TargetPlatform.linux));
  }

  testWidgets('en el móvil los submenús se abren y se vuelve', (tester) async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.phone);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FluxerQuiz.available.value = {'s1:u1'};
    addTearDown(() => FluxerQuiz.available.value = const {});
    await tester.runAsync(_loadFonts);
    await tester.pumpWidget(_host(const LeftSidebar()));
    await tester.pump(const Duration(seconds: 1));
    // Quien llevaba varias medallas enseña solo la primera.
    FluxerRewards.remember('s1:u1', {
      'title': 'Novato',
      'badges': [
        {'id': 1, 'name': 'Primera película', 'rarity': 'gold'},
        {'id': 2, 'name': 'Otra', 'rarity': 'silver'},
      ],
    });
    addTearDown(() => FluxerRewards.equipped.value = const {});
    await tester.tap(find.byIcon(Icons.menu));
    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await settle();
    await _shot(tester, 'menu_phone');
    expect(find.byTooltip('Primera película'), findsOneWidget);
    expect(find.byTooltip('Otra'), findsNothing);
    for (final id in ['libraries', 'achievements', 'account']) {
      await tester.tap(find.byKey(ValueKey('fluxer-menu-$id')));
      await settle();
      await _shot(tester, 'menu_${id}_phone');
      await tester.tap(find.byKey(const ValueKey('fluxer-menu-back')));
      await settle();
      expect(find.byKey(const ValueKey('sidebar-home')), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final (layout, size) in [
    (InterfaceLayout.tv, const Size(960, 540)),
    (InterfaceLayout.desktop, const Size(1600, 900)),
    (InterfaceLayout.phone, const Size(390, 844)),
  ]) {
    testWidgets('al volver se sigue en el submenú (${layout.name})', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(const LeftSidebar()));
      final phone = layout == InterfaceLayout.phone;
      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
      }

      Future<void> openBar() async {
        if (phone) {
          await tester.tap(find.byIcon(Icons.menu));
        } else {
          _focusOf(tester, const ValueKey('sidebar-home')).requestFocus();
        }
        await settle();
      }

      Finder row(String id) => find.byKey(ValueKey('fluxer-menu-$id'));
      String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
      NavigatorState nav() => tester.state<NavigatorState>(find.byType(Navigator).first);

      await settle();
      await openBar();
      await tester.tap(row('achievements'));
      await settle();
      await tester.tap(find.text('Resumen'));
      await settle();
      expect(find.text('resumen abierto'), findsOneWidget);
      // Con otra pantalla encima, Atrás no es de la barra.
      expect(InlineBackInterceptor.handleBack(), isFalse);
      nav().pop();
      await settle();
      expect(find.text('resumen abierto'), findsNothing);
      expect(row('back'), findsOneWidget);
      expect(row('my-avatars'), findsOneWidget);
      if (!phone) expect(focused(), 'FluxerMenuSummary');

      // Atrás: al menú principal; en el móvil, otro la cierra.
      expect(InlineBackInterceptor.handleBack(), isTrue);
      await settle();
      expect(row('back'), findsNothing);
      if (!phone) expect(focused(), 'FluxerMenuAchievements');
      expect(InlineBackInterceptor.handleBack(), phone);
      await settle();
      if (phone) {
        expect(find.byIcon(Icons.menu), findsOneWidget);
        await openBar();
      }

      // De una biblioteca se vuelve con la barra cerrada, y al abrirla sale su submenú.
      await tester.tap(row('libraries'));
      await settle();
      await tester.tap(find.text('Lib 1'));
      await settle();
      expect(find.text('biblioteca abierta'), findsOneWidget);
      nav().pop();
      await settle();
      expect(find.text('Lib 1'), findsNothing);
      if (phone) {
        // Cerrada queda fuera de la pantalla.
        expect(row('back').hitTestable(), findsNothing);
        expect(find.byIcon(Icons.menu), findsOneWidget);
      } else {
        // Cerrada enseña los iconos del submenú, no los del principal.
        expect(row('back'), findsOneWidget);
        expect(find.byKey(const ValueKey('sidebar-home')), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(layout == InterfaceLayout.desktop ? TargetPlatform.linux : TargetPlatform.android));
  }

  for (final (layout, size) in [(InterfaceLayout.tv, const Size(960, 540)), (InterfaceLayout.phone, const Size(390, 844))]) {
    testWidgets('resumen (${layout.name})', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fetch = FluxerRewards.fetch;
      addTearDown(() => FluxerRewards.fetch = fetch);
      FluxerRewards.fetch = () async => _rewards;
      await tester.runAsync(_loadFonts);
      await tester.pumpWidget(_host(const FluxerRewardsSummaryScreen()));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await _shot(tester, 'summary_${layout.name}');
      expect(find.text('Maratón de medianoche'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  for (final (layout, size) in [
    (InterfaceLayout.tv, const Size(960, 540)),
    (InterfaceLayout.phone, const Size(390, 844)),
    (InterfaceLayout.desktop, const Size(1600, 900)),
  ]) {
    testWidgets('logros y avatares: se ven, y cada uno se abre (${layout.name})', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fetch = FluxerRewards.fetch;
      addTearDown(() => FluxerRewards.fetch = fetch);
      FluxerRewards.fetch = () async => _rewards;
      final shots = Platform.environment['FLUXER_SHOTS'];
      if (shots != null) {
        await tester.runAsync(() async {
          for (final (family, path) in [
            ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
            ('MaterialIcons', '/home/devilgaia/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
          ]) {
            await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
          }
        });
      }
      final boundary = GlobalKey();
      Future<void> shot(String name) async {
        if (shots == null) return;
        await tester.runAsync(() async {
          final image = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/${name}_${layout.name}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      for (final avatars in [false, true]) {
        final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => avatars ? const FluxerAvatarsScreen() : const FluxerRewardsScreen())]);
        await tester.pumpWidget(RepaintBoundary(
          key: boundary,
          child: MaterialApp.router(
            key: ValueKey(avatars),
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
            locale: const Locale('es'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        final name = avatars ? 'avatars' : 'achievements';
        await shot(name);
        if (avatars) {
          await _tryAvatars(tester, layout, shot);
          continue;
        }
        if (layout == InterfaceLayout.tv) {
          // Con el mando: el foco empieza en el primero.
          await tester.pump(const Duration(milliseconds: 300));
          await shot('${name}_focus');
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
        } else {
          await tester.tap(find.text('Primera película').first);
        }
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Medalla'), findsOneWidget);
        expect(find.text('Título «Novato»'), findsOneWidget);
        expect(tester.widgetList<Switch>(find.byType(Switch)).every((w) => !w.value), isTrue);
        await shot('${name}_open');
        await tester.tap(find.text('Cerrar'));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Cerrar'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('Sagas: arriba «Ver todas», cada una con su carátula y el texto entero', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await FluxerServers.add('s1');
    const names = [
      'Anexo:Fase Seis del Universo cinematográfico de Marvel',
      'Saga de Los Vengadores',
      'Universo cinematográfico de Marvel',
      'tetralogía de Los juegos del hambre',
      'Trilogía de Spider-Man',
      'Dune',
      'Fase Uno del Universo cinematográfico de Marvel',
    ];
    FluxerMenuLists.debugSet(sagas: [
      for (final (i, name) in names.indexed) (key: '$i', name: name, image: 'poster-$i', route: () => '/fluxer/saga-$i'),
    ]);
    addTearDown(() => FluxerMenuLists.debugSet());
    final posters = <String, ImageProvider>{};
    await tester.runAsync(() async {
      await _loadFonts();
      for (var i = 0; i < names.length; i++) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final hue = (i * 47.0) % 360;
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 120, 180),
          Paint()
            ..shader = ui.Gradient.linear(Offset.zero, const Offset(120, 180), [
              HSVColor.fromAHSV(1, hue, 0.7, 0.9).toColor(),
              HSVColor.fromAHSV(1, (hue + 40) % 360, 0.8, 0.25).toColor(),
            ]),
        );
        canvas.drawCircle(const Offset(60, 70), 30, Paint()..color = const Color(0x66FFFFFF));
        final image = await recorder.endRecording().toImage(120, 180);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        posters['poster-$i'] = MemoryImage(png!.buffer.asUint8List());
      }
    });
    FluxerGamingMenu.debugThumb = (url) => posters[url]!;
    addTearDown(() => FluxerGamingMenu.debugThumb = null);

    final outside = FocusNode(debugLabel: 'contenido');
    addTearDown(outside.dispose);
    await tester.pumpWidget(_host(Row(children: [const LeftSidebar(), Focus(focusNode: outside, child: const SizedBox(width: 50, height: 50))])));
    await tester.pump(const Duration(seconds: 1));
    _focusOf(tester, const ValueKey('sidebar-home')).requestFocus();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }

    for (var i = 0; i < 6 && focused() != 'FluxerMenuSagas'; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(focused(), 'FluxerMenuSagas');
    await press(LogicalKeyboardKey.enter);
    expect(focused(), 'FluxerMenuFirst');
    // Seleccionado, con el texto que se desplaza (solo esa fila).
    final seeAll = find.byKey(const ValueKey('fluxer-menu-all-/fluxer/sagas'));
    expect(tester.widget<MarqueeText>(find.descendant(of: seeAll, matching: find.byType(MarqueeText))).text, 'Ver todas las sagas');
    expect(find.descendant(of: find.byKey(const ValueKey('fluxer-menu-saga-1')), matching: find.byType(MarqueeText)), findsNothing);
    await _shot(tester, 'menu_sagas');
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused(), 'FluxerMenuRow saga-0');
    final start = tester.getTopLeft(find.text(names.first).first).dx;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Pasada la espera del principio, el nombre largo se desplaza.
    expect(tester.getTopLeft(find.text(names.first).first).dx, lessThan(start));
    await _shot(tester, 'menu_sagas_scroll');
    // Al cerrar la barra se quedan las carátulas, en el mismo sitio y sin nombres.
    final saga = find.byKey(const ValueKey('fluxer-menu-saga-1'));
    final open = tester.getTopLeft(find.descendant(of: saga, matching: find.byType(Image)));
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    await press(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(names[1]), findsNothing);
    expect(find.byKey(const ValueKey('sidebar-home')), findsNothing);
    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    expect(find.byIcon(Icons.movie_filter_outlined), findsOneWidget);
    expect(tester.getTopLeft(find.descendant(of: saga, matching: find.byType(Image))), open);
    await _shot(tester, 'menu_sagas_closed');
    // Y al volver a la barra se abre y se sigue en él.
    outside.requestFocus();
    await tester.pump(const Duration(seconds: 1));
    expect(LeftSidebar.isFocusedNotifier.value, isFalse);
    _focusOf(tester, const ValueKey('fluxer-menu-all-/fluxer/sagas')).requestFocus();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    // El texto no se encoge: todas con el mismo tamaño.
    final sizes = {for (final name in names.skip(1)) tester.widget<Text>(find.text(name)).style?.fontSize};
    expect(sizes.length, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('con el ratón fuera se queda el submenú, con sus iconos', (tester) async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.desktop);
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);
    await tester.pumpWidget(_host(const LeftSidebar()));
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1200, 400));
    addTearDown(mouse.removePointer);
    Future<void> move(Offset to) async {
      await mouse.moveTo(to);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    for (final (id, icon, inside) in [
      ('achievements', Icons.emoji_events_outlined, Icons.redeem_rounded),
      ('account', Icons.person_outline_rounded, Icons.speed_rounded),
    ]) {
      await move(const Offset(30, 400));
      await tester.tap(find.byKey(ValueKey('fluxer-menu-$id')));
      await move(const Offset(1200, 400));
      expect(find.byKey(const ValueKey('sidebar-home')), findsNothing);
      expect(find.byIcon(icon), findsOneWidget);
      expect(find.byIcon(inside), findsOneWidget);
      await _shot(tester, 'menu_${id}_closed');
      await move(const Offset(30, 400));
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('fluxer-menu-back')));
      await move(const Offset(1200, 400));
      expect(find.byKey(const ValueKey('sidebar-home')), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('Universos: submenú con «Ver todos» arriba y cada uno con su imagen', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await FluxerServers.add('s1');
    await tester.runAsync(() async {
      await _loadFonts();
      await FluxerHubHome.replace({'universes': true});
    });
    addTearDown(() => FluxerHubHome.replace(null));
    FluxerMenuLists.debugSet(universes: [
      for (final (i, name) in ['Harry Potter', 'Star Wars', 'El Señor de los Anillos'].indexed)
        (key: '$i', name: name, image: null, route: () => '/library/$i'),
    ]);
    addTearDown(() => FluxerMenuLists.debugSet());

    await tester.pumpWidget(_host(const LeftSidebar()));
    await tester.pump(const Duration(seconds: 1));
    _focusOf(tester, const ValueKey('sidebar-home')).requestFocus();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }

    for (var i = 0; i < 8 && focused() != 'FluxerMenuUniverses'; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(focused(), 'FluxerMenuUniverses');
    await press(LogicalKeyboardKey.enter);
    expect(focused(), 'FluxerMenuFirst');
    expect(find.descendant(of: find.byKey(const ValueKey('fluxer-menu-all-/fluxer/universes')), matching: find.byType(MarqueeText)), findsOneWidget);
    await _shot(tester, 'menu_universos');
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused(), 'FluxerMenuRow universe-0');
    // Con la flecha izquierda se vuelve al menú, a «Universos».
    await press(LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'FluxerMenuUniverses');
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('biblioteca abierta'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

/// Moverse enseña cada uno, las pestañas filtran y solo se puede poner lo que tiene.
Future<void> _tryAvatars(WidgetTester tester, InterfaceLayout layout, Future<void> Function(String) shot) async {
  Future<void> press(LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump(const Duration(milliseconds: 400));
  }

  Finder tile(int id) => find.byKey(ValueKey('avatar-$id'));
  expect(find.text('15 de 60 conseguidos'), findsOneWidget);

  if (layout == InterfaceLayout.tv) {
    expect(find.text('Quitarme este avatar'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowRight);
    expect(find.text('Te tocó en el regalo de bienvenida.'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowRight);
    expect(find.text('Te lo dio Fluxer.'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowRight);
    expect(find.text('Ve 3 películas de la saga'), findsOneWidget);
    expect(find.text('Usar como avatar'), findsNothing);
    await shot('avatars_focus');
    // El resumen de los que faltan los abre y sigue por el primero.
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowRight);
    await shot('avatars_more');
    await press(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('1 avatar más sin conseguir'), findsNothing);
    expect(find.text('Avatar secreto'), findsOneWidget);
    await shot('avatars_secret');
    // Del último de la fila al botón, y vuelta.
    for (var i = 0; i < 5; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    await shot('avatars_down');
    expect(find.text('Pack · Completo'), findsOneWidget);
    for (var i = 0; i < 14; i++) {
      await press(LogicalKeyboardKey.arrowRight);
    }
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'FluxerAvatarWear');
    await shot('avatars_button');
    await press(LogicalKeyboardKey.arrowLeft);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'FluxerAvatar');
    for (var i = 0; i < 5; i++) {
      await press(LogicalKeyboardKey.arrowUp);
    }
    // Arriba, las pestañas.
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('FluxerAvatar'));
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.select);
    await shot('avatars_tab');
    expect(find.textContaining('sin conseguir'), findsNothing);
  } else {
    await tester.tap(tile(2));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Ve 3 películas de la saga'), findsOneWidget);
    expect(find.text('Usar como avatar'), findsNothing);
    await shot('avatars_open');
    if (layout == InterfaceLayout.phone) {
      await tester.tapAt(const Offset(20, 20));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.tap(find.text('Conseguidos'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tile(2), findsNothing);
    expect(tile(3), findsOneWidget);
    await tester.tap(tile(3));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Usar como avatar'), findsOneWidget);
    await shot('avatars_owned');
  }
}

final _rewards = <String, dynamic>{
  'syncing': false,
  'equipped': {'avatar_id': 1, 'title_id': null, 'title': 'Novato', 'badges': <Object>[]},
  'rarities': [{'key': 'gold', 'frame_url': null}],
  'groups': [{'id': 1, 'name': 'Películas'}],
  'achievements': [
    {'id': 1, 'group_id': 1, 'rarity': 'bronze', 'name': 'Primera película', 'description': 'Ve una película', 'title': 'Novato', 'owned': true},
    {'id': 2, 'group_id': 1, 'rarity': 'gold', 'name': 'Maratón de medianoche', 'description': 'Ve cien películas', 'title': 'Trasnochador sin remedio', 'owned': false, 'progress': {'current': 37, 'target': 100}},
    {'id': 3, 'group_id': null, 'secret': true, 'owned': false},
  ],
  'packs': [
    {
      'name': 'Básicos',
      'description': 'Los de empezar',
      'avatars': [
        {'id': 1, 'name': 'Luna', 'owned': true, 'source': 'rule', 'how': 'Ve una película', 'earned_at': '2026-12-14T10:00:00+00:00', 'image_url': ''},
        {'id': 2, 'name': 'Cazador', 'how': 'Ve 3 películas de la saga', 'owned': false, 'image_url': '', 'progress': {'current': 1, 'target': 3}},
        {'id': 3, 'name': 'Robot', 'owned': true, 'new': true, 'source': 'gift', 'image_url': ''},
        {'id': 4, 'secret': true, 'owned': false},
        {'id': 5, 'name': 'Robot 5', 'owned': true, 'source': 'admin', 'image_url': ''},
        {'id': 6, 'name': 'Robot 6', 'owned': false, 'image_url': ''},
      ],
    },
    for (final (name, first, owned) in [('Ciencia ficción', 10, 0), ('Fantasía', 30, 1), ('Terror', 50, 1), ('Completo', 70, 10)])
      {
        'name': name,
        'more': name == 'Fantasía',
        'avatars': [
          for (var i = first; i < first + (owned == 10 ? 10 : owned == 0 ? 18 : 13); i++)
            {'id': i, 'name': '$name $i', 'how': 'Ve 5 películas', 'owned': i < first + owned, 'source': 'rule', 'image_url': ''},
        ],
      },
  ],
};
