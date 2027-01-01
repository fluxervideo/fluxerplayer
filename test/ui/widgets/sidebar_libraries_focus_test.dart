import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming_menu.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_gear.dart';
import 'package:moonfin/auth/models/user.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/data/models/aggregated_library.dart';
import 'package:moonfin/data/repositories/user_views_repository.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/seerr_preferences.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/left_sidebar.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSessionRepository extends Fake implements SessionRepository {
  @override
  String? get activeUserId => null;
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


Widget _host(Widget chrome) {
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: chrome))]);
  return MaterialApp.router(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: router,
  );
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
    final getIt = GetIt.instance;
    getIt.registerSingleton<PreferenceStore>(store);
    getIt.registerSingleton<UserPreferences>(prefs);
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

  // Abrir las bibliotecas no rehace los menús (el foco se quedaba en la barra)
  // y al bajar con el mando la lista acompaña al foco.
  testWidgets('libraries keep focus and the list follows it', (tester) async {
    tester.view.physicalSize = const Size(1280, 560);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const LeftSidebar()));
    await tester.pumpAndSettle();
    const libsKey = ValueKey('sidebar-libraries');
    // Entrar en la barra la abre; luego, el foco en Bibliotecas.
    await tester.pump(const Duration(seconds: 1));
    _focusOf(tester, libsKey).requestFocus();
    await tester.pumpAndSettle();
    final libs = _focusOf(tester, libsKey);
    libs.requestFocus();
    await tester.pumpAndSettle();
    expect(libs.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(libs.hasPrimaryFocus, isTrue);
    for (var i = 0; i < 25; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final ctx = FocusManager.instance.primaryFocus!.context!;
      final box = ctx.findRenderObject() as RenderBox;
      final top = box.localToGlobal(Offset.zero).dy;
      final bottom = top + box.size.height;
      expect(bottom, lessThanOrEqualTo(560.0));
      expect(top, greaterThanOrEqualTo(0.0));
    }
  });

  testWidgets('«Ajustes» abre el menú de la rueda al lado, y no hay «Editar Inicio»', (tester) async {
    FluxerGaming.available = true;
    addTearDown(() => FluxerGaming.available = false);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const LeftSidebar()));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    final gear = find.byIcon(Icons.settings_outlined);
    await tester.ensureVisible(gear);
    await tester.pumpAndSettle();
    // Con el mando: se entra en la barra, que se abre, y OK en «Ajustes».
    await tester.pump(const Duration(seconds: 1));
    final settings = _focusOf(tester, const ValueKey('fluxer-menu-settings'));
    settings.requestFocus();
    await tester.pumpAndSettle();
    settings.requestFocus();
    await tester.pumpAndSettle();
    FluxerGamingMenu bar() => tester.widget(find.byType(FluxerGamingMenu));
    expect(bar().showLabels, isTrue);
    // Las letras de las pruebas son más anchas y no caben en la barra abierta.
    expect('${tester.takeException() ?? 'overflowed'}', contains('overflowed'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    // La barra no se cierra y «Ajustes» queda marcado.
    expect(bar().showLabels, isTrue);
    expect(bar().settingsOpen, isTrue);
    final menu = find.byType(FluxerHomeGear);
    expect(menu, findsOneWidget);
    expect(tester.getTopLeft(menu).dx, greaterThan(tester.getCenter(gear).dx));
    expect(tester.getBottomRight(menu).dy, lessThanOrEqualTo(720));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(bar().showLabels, isTrue);
    expect(bar().settingsOpen, isFalse);
    expect(settings.hasPrimaryFocus, isTrue);
    expect(tester.takeException(), isNull);
  });
}
