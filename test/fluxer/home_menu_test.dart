import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin/auth/models/server.dart';
import 'package:moonfin/auth/models/user.dart';
import 'package:moonfin/auth/repositories/server_repository.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/auth/store/authentication_store.dart';
import 'package:moonfin/data/models/home_row.dart';
import 'package:moonfin/data/services/app_update_service.dart';
import 'package:moonfin/fluxer/gaming/fluxer_achievement_image.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/gaming/fluxer_rewards.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_arrange.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_menu.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_bar.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_metrics.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_rows.dart';
import 'package:moonfin/fluxer/hub/fluxer_servers.dart';
import 'package:moonfin/fluxer/hub/fluxer_subscription_card.dart';
import 'package:moonfin/fluxer/update/fluxer_update_gate.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/home/home_row_source.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_navbar.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/ui/widgets/user_menu_dialog.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show ServerType;

import '../ui/widgets/bottom_nav/bottom_nav_fakes.dart';

class _Session extends Fake implements SessionRepository {
  String? switchedTo;
  @override
  String? get activeServerId => 's';
  @override
  String? get activeUserId => 'u1';
  @override
  int get activeSiloSiblingCount => 0;
  @override
  Stream<SessionState> get stateStream => const Stream.empty();
  @override
  Future<bool> switchCurrentSession({required String serverId, required String userId, String? username, String? password, bool validateToken = false}) async {
    switchedTo = userId;
    return true;
  }
}

class _Servers extends Fake implements ServerRepository {
  @override
  Future<void> loadStoredServers() async {}
  @override
  List<Server> get servers => [
        Server(id: 's', name: 'Servidor', address: 'https://s', version: '1', serverType: ServerType.emby, dateAdded: DateTime(2026)),
      ];
}

class _Users extends Fake implements AuthenticationStore {
  @override
  List<PrivateUser> getUsers(String serverId) => [
        PrivateUser(id: 'u1', name: 'Usuario', serverId: 's', accessToken: '', lastUsed: DateTime(2026, 2)),
        PrivateUser(id: 'u2', name: 'Otra cuenta', serverId: 's', accessToken: '', lastUsed: DateTime(2026)),
      ];
}

class _Rows extends ChangeNotifier implements HomeRowSource {
  @override
  List<HomeRow> get rows => const [];
  @override
  bool get isLoading => false;
  @override
  bool get hasDeferredSections => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final shot = GlobalKey();
  late _Session session;
  late BuildContext page;
  final visited = <String>[];

  setUpAll(() async {
    final root = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    if (!Directory(root).existsSync()) return;
    Future<void> load(String family, List<String> files) async {
      final loader = FontLoader(family);
      for (final file in files) {
        loader.addFont(File('$root/$file').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await loader.load();
    }
    await load('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
    await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
  });

  setUp(() async {
    await setUpBottomNav();
    session = _Session();
    GetIt.instance
      ..registerSingleton<SessionRepository>(session)
      ..registerSingleton<ServerRepository>(_Servers())
      ..registerSingleton<AuthenticationStore>(_Users());
    await FluxerServers.add('s');
    await FluxerServers.addUser('s', 'u1');
    await FluxerServers.addUser('s', 'u2');
    FluxerGaming.available = true;
    FluxerHomeArrange.debugData = {'rows': <dynamic>[]};
    FluxerRewards.equipped.value = {
      's:u1': FluxerEquipped({'title': 'Devorador de series', 'badges': [
        {'id': 1, 'name': 'Chapa', 'rarity': 'epic'},
      ]}),
    };
    FluxerSubscriptionCard.debugMe = {
      'plan': {'name': 'Plan Mensual', 'status': 'active', 'auto_renew': true, 'balance_covers_next_renewal': true},
      'customer': {'email': 'usuario@example.com', 'balance': 12, 'groups': ['Miembro inaugural']},
    };
    FluxerRewards.fetch = () async => null;
    visited.clear();
  });

  tearDown(() async {
    fluxerKnownUpdate.value = null;
    FluxerHomeMenu.open.value = false;
    FluxerQuiz.available.value = const {};
    FluxerRewards.fetch = () async => null;
    FluxerSubscriptionCard.debugMe = null;
    FluxerRewards.equipped.value = const {};
    FluxerHomeArrange.debugData = null;
    FluxerGaming.available = false;
    PlatformDetection.setTvMode(false);
    await tearDownBottomNav();
  });

  Future<void> open(WidgetTester tester, Size size, InterfaceLayout layout, {bool update = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PlatformDetection.setInterfaceLayout(layout);
    PlatformDetection.setTvMode(layout == InterfaceLayout.tv);
    GoRoute route(String path) => GoRoute(
          path: path,
          builder: (context, state) {
            visited.add(state.uri.toString());
            return Scaffold(body: Builder(builder: (context) {
              page = context;
              return const SizedBox.expand();
            }));
          },
        );
    final router = GoRouter(initialLocation: '/home', routes: [route('/home'), route('/:a'), route('/:a/:b')]);
    addTearDown(router.dispose);
    await tester.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp.router(
        locale: const Locale('es'),
        theme: ThemeData.dark(),
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ));
    showUserMenu(page);
    if (update) {
      fluxerKnownUpdate.value = DesktopUpdateInfo(version: '9.0.0-beta.2', downloadUri: Uri.parse('https://x'), releaseNotesUrl: '');
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> save(WidgetTester tester, String name) async {
    final dir = Platform.environment['NEW_HOME_SHOTS'];
    if (dir == null) return;
    await tester.runAsync(() async {
      final box = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await (await box.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }

  const sizes = {
    'escritorio': (Size(1600, 900), InterfaceLayout.desktop),
    'escritorio-estrecho': (Size(900, 640), InterfaceLayout.desktop),
    'tele': (Size(960, 540), InterfaceLayout.tv),
    'movil': (Size(400, 889), InterfaceLayout.phone),
    'movil-pequeno': (Size(320, 600), InterfaceLayout.phone),
    'movil-tumbado': (Size(844, 390), InterfaceLayout.phone),
  };

  for (final MapEntry(key: name, value: (size, layout)) in sizes.entries) {
    for (final update in [false, true]) {
      testWidgets('el menú del perfil en $name${update ? ' con versión nueva' : ''}', (tester) async {
        await open(tester, size, layout, update: update);
        expect(tester.takeException(), isNull);
        expect(find.byType(FluxerHomeMenu), findsOneWidget);
        expect(FluxerHomeMenu.open.value, isTrue);
        for (final text in ['Mis avatares', 'Ajustes', 'Editar Inicio', 'Cerrar sesión', 'Otra cuenta', 'Recargar saldo', 'Plan Mensual']) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        // Se paga con el saldo: nada que suene a cobros automáticos.
        expect(find.textContaining('automática'), findsNothing);
        // La chapa, al lado del nombre; «Miembro inaugural», al lado del título.
        double middle(Finder f) => tester.getCenter(f).dy;
        expect(middle(find.byType(FluxerMedal)), closeTo(middle(find.text('Usuario').first), 12));
        expect(middle(find.text('Miembro inaugural')), closeTo(middle(find.text('Devorador de series')), 6));
        // Lo que es para ver no va en el perfil.
        for (final text in ['Géneros', 'Temáticas']) {
          expect(find.text(text), findsNothing);
        }
        // La versión, o en su sitio el botón de actualizar, siempre a la vista.
        final bottom = update ? find.text('Actualizar a la beta 2') : find.textContaining('FluxerPlayer', findRichText: true);
        expect(bottom, findsWidgets);
        expect(tester.getRect(bottom.last).bottom, lessThan(size.height));
        await save(tester, 'menu-$name${update ? '-act' : ''}');
        await close(tester);
      });
    }
  }

  testWidgets('la foto de abajo abre el mismo menú que la de arriba', (tester) async {
    usePhoneView(tester);
    await tester.pumpWidget(RepaintBoundary(key: shot, child: MaterialApp(
      locale: const Locale('es'),
      theme: ThemeData.dark(),
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: NavigationLayout(activeRoute: '/home', fluxerBare: true, child: SizedBox.expand())),
    )));
    await tester.pump(const Duration(milliseconds: 300));
    final bar = find.byType(BottomNavbar);
    // Cuando el Hub dice que hay Quiz, ocupa el sitio de Bibliotecas.
    expect(find.descendant(of: bar, matching: find.text('Quiz')), findsNothing);
    FluxerQuiz.available.value = {'s:u1'};
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: bar, matching: find.text('Quiz')), findsOneWidget);
    expect(find.descendant(of: bar, matching: find.text('Bibliotecas')), findsNothing);
    await save(tester, 'menu-barra-abajo');
    await tester.tapAt(tester.getCenter(bar) + Offset(tester.getSize(bar).width / 2 - 50, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(FluxerHomeMenu), findsOneWidget);
    await close(tester);
  });

  testWidgets('la foto de arriba queda marcada con el menú abierto', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PlatformDetection.setInterfaceLayout(InterfaceLayout.desktop);
    final model = FluxerNewHomeModel(_Rows());
    addTearDown(model.dispose);
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(RepaintBoundary(key: shot, child: MaterialApp(
      locale: const Locale('es'),
      theme: ThemeData.dark(),
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Builder(builder: (context) => Align(
        alignment: Alignment.topCenter,
        child: FluxerHomeBar(
          model: model,
          metrics: FluxerHomeMetrics.of(context, const Size(1600, 900), GetIt.instance<UserPreferences>()),
          focusNode: node,
          focusColor: Colors.white,
          onUp: () => false,
          onDown: () => false,
        ),
      ))),
    )));
    await tester.pump(const Duration(milliseconds: 300));
    final ring = find.descendant(
      of: find.byType(FluxerHomeBar),
      matching: find.byWidgetPredicate((w) => w is ValueListenableBuilder<bool> && w.valueListenable == FluxerHomeMenu.open),
    );
    bool marked() => find.descendant(of: ring, matching: find.byType(DecoratedBox)).evaluate().isNotEmpty;
    expect(marked(), isFalse);
    await tester.tap(find.byType(FluxerHomeAvatar));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(FluxerHomeMenu), findsOneWidget);
    expect(marked(), isTrue);
    await save(tester, 'menu-escritorio-barra');
    await close(tester);
  });

  testWidgets('con más de un título, se despliegan y se cambia', (tester) async {
    FluxerRewards.equipped.value = {'s:u1': FluxerEquipped({'title': 'Devorador de series', 'title_id': 1})};
    var titles = 1;
    FluxerRewards.fetch = () async => {
          'equipped': {'title': 'Devorador de series', 'title_id': 1},
          'achievements': [
            {'id': 1, 'owned': true, 'title': 'Devorador de series'},
            if (titles > 1) {'id': 2, 'owned': true, 'title': 'Noctámbulo'},
            {'id': 3, 'owned': false, 'title': 'Sin conseguir'},
          ],
        };
    await open(tester, const Size(400, 889), InterfaceLayout.phone);
    expect(find.byIcon(Icons.expand_more_rounded), findsNothing);
    titles = 2;
    FluxerRewards.changed.value++;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.expand_more_rounded), findsOneWidget);
    await save(tester, 'menu-movil-titulo');
    await tester.tap(find.text('Devorador de series'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Noctámbulo'), findsOneWidget);
    expect(find.text('Sin conseguir'), findsNothing);
    await save(tester, 'menu-movil-titulos');
    await close(tester);
  });

  testWidgets('tocar otra cuenta cambia a ella, y Atrás cierra', (tester) async {
    await open(tester, const Size(400, 889), InterfaceLayout.phone);
    await tester.tap(find.text('Usuario').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(session.switchedTo, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(FluxerHomeMenu), findsNothing);
    expect(FluxerHomeMenu.open.value, isFalse);
    await close(tester);
  });

  testWidgets('«Editar Inicio» abre el orden del Inicio, si han llegado las filas', (tester) async {
    await open(tester, const Size(400, 889), InterfaceLayout.phone);
    // Uno solo: no se repite entre los botones.
    expect(find.text('Ordenar Inicio'), findsNothing);
    await tester.tap(find.text('Editar Inicio'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(FluxerHomeArrange.asked.value, isTrue);
    expect(find.byType(FluxerHomeMenu), findsNothing);
    FluxerHomeArrange.asked.value = false;
    await close(tester);

    FluxerHomeArrange.debugData = null;
    await open(tester, const Size(400, 889), InterfaceLayout.phone);
    expect(find.text('Editar Inicio'), findsNothing);
    await close(tester);
  });

  testWidgets('cerrar sesión pregunta antes', (tester) async {
    await open(tester, const Size(400, 889), InterfaceLayout.phone);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('¿Cerrar la sesión de Usuario en este aparato?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FluxerHomeMenu), findsOneWidget);
    await close(tester);
  });

  testWidgets('con el mando se llega a todo y OK abre', (tester) async {
    await open(tester, const Size(960, 540), InterfaceLayout.tv);
    String? focused() => (FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<Semantics>())?.properties.label;
    expect(focused(), 'Mis avatares');
    final seen = <String>{};
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 200));
      if (focused() case final label?) seen.add(label);
    }
    for (final key in [
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ]) {
      await press(key);
    }
    expect(seen, containsAll(['Otra cuenta', 'Cerrar sesión', 'Editar Inicio', 'Ajustes']));
    for (var i = 0; i < 4; i++) {
      await press(LogicalKeyboardKey.arrowLeft);
    }
    await save(tester, 'menu-tele-izquierda');
    expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<FluxerSubscriptionCard>(), isNotNull);
    await close(tester);
  });
}
