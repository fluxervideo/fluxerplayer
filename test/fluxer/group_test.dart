import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/models/server.dart';
import 'package:moonfin/auth/repositories/server_repository.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/fluxer_strings.dart';
import 'package:moonfin/fluxer/group/fluxer_group.dart';
import 'package:moonfin/fluxer/group/fluxer_group_backend.dart';
import 'package:moonfin/fluxer/group/fluxer_group_code_screen.dart';
import 'package:moonfin/fluxer/group/fluxer_group_new_screen.dart';
import 'package:moonfin/fluxer/group/fluxer_group_panel.dart';
import 'package:moonfin/fluxer/group/fluxer_group_room_screen.dart';
import 'package:moonfin/fluxer/group/fluxer_group_screen.dart';
import 'package:moonfin/fluxer/intro/fluxer_intro.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:moonfin/watch_party/silo_watch_party_manager.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Con FLUXER_SHOTS=<carpeta> guarda cada pantalla como imagen.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/group_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

class _Server extends Fake implements Server {
  @override
  String get id => 's1';
  @override
  String get address => 'https://uno.test';
}

class _Servers extends Fake implements ServerRepository {
  @override
  List<Server> get servers => [_Server()];
}

class _Session extends Fake implements SessionRepository {
  @override
  String? get activeServerId => 's1';
  @override
  String? get activeUserId => 'u';
}

class _Items extends Fake implements ItemsApi {
  @override
  Future<Map<String, dynamic>> getItem(String itemId, {String? mediaSourceId, String? fields}) async {
    if (itemId == 'prohibida') throw StateError('404');
    return {'Id': itemId, 'Name': 'Una película', 'Type': 'Movie', 'ProductionYear': 2021, 'RunTimeTicks': 72000000000};
  }
}

class _Images extends Fake implements ImageApi {}

class _Client extends Fake implements MediaServerClient {
  @override
  String get baseUrl => 'https://uno.test';
  @override
  String? get userId => 'u';
  @override
  ServerType get serverType => ServerType.emby;
  @override
  final ItemsApi itemsApi = _Items();
  @override
  final ImageApi imageApi = _Images();
}

class _Player extends Fake implements PlaybackManager {
  @override
  final PlayerState state = PlayerState();
  @override
  StreamResolutionResult? get currentResolution => null;
  @override
  PlaybackBringupState bringupState = const PlaybackBringupState.idle();
  @override
  Future<void> stop({bool userInitiated = true}) async {}
  @override
  void setTransportInterceptor(Future<bool> Function(TransportAction action, {Duration? position})? interceptor) {}
}

GroupJson _content([String id = 'peli1']) => {'server_url': 'https://uno.test/', 'item_id': id, 'title': 'Una película', 'type': 'Movie', 'duration': 7200};

/// Un Hub de mentira con una sala, la 482715.
class _Hub {
  final asked = <(String, String, GroupJson?)>[];
  bool host = true;
  String policy = 'host_only';
  String phase = 'lobby';
  GroupJson? command;
  int seq = 1;
  bool gone = false, staged = true;

  GroupJson room({bool mine = true}) => {
        'room_id': 'r1', 'name': 'Noche de palomitas', 'public': true, 'max_members': 20, 'code': '482715', 'phase': phase,
        'playback_state': phase == 'lobby' ? 'idle' : 'waiting', 'selection_mode': 'host_pick', 'selection_revision': 1, 'selected_content_id': staged ? 'peli1' : null, 'content': _content(),
        'guest_control_policy': policy, 'is_paused': true, 'anchor_position_seconds': 0, 'generation': 1, 'chat_enabled': false, 'reactions_enabled': true,
        'wait_seconds': 10, 'invite_url': 'https://hub.test/grupo/482715', 'host_member_id': host ? 'd1' : 'd2',
        'members': [
          for (final (id, name, status) in [('d1', 'Marina', 'ready'), ('d2', 'Laura', 'ready'), ('d3', 'Sergio', 'joining')])
            {'profile_id': id, 'display_name': name, 'is_host': id == (host ? 'd1' : 'd2'), 'connected': true, 'status': status, if (mine) 'is_self': id == 'd1'},
        ],
        if (mine) ...{'self_member_id': 'd1', 'self_role': host ? 'host' : 'guest', 'self_can_control_transport': host || policy != 'host_only', 'attached_session_id': null},
      };

  GroupJson summary(String id, String name, {String item = 'peli1', bool mine = false, bool public = true, String phase = 'lobby', int count = 3}) => {
        'room_id': id, 'name': name, 'public': public, 'mine': mine, 'host_name': 'Laura', 'member_count': count, 'max_members': 8, 'full': count == 8,
        'phase': phase, 'position_seconds': 2520, 'content': _content(item),
      };

  Future<GroupJson> call(String method, String path, [GroupJson? data]) async {
    asked.add((method, path, data));
    if (gone) throw const GroupError('not_found');
    switch (path) {
      case '':
        return {
          'can_public': true,
          'rooms': [
            summary('r1', 'Noche de palomitas'),
            summary('r2', 'Sala de Laura', phase: 'playing'),
            summary('r3', 'Estreno de la semana', count: 8),
            summary('r4', 'De lo que no tiene', item: 'prohibida'),
          ],
        };
      case '/find':
        if (data!['code'] != '482715') throw const GroupError('not_found');
        return {'room': summary('r1', 'Noche de palomitas')};
      case '/join':
        host = false;
        return {'room': room(), 'token': 't'};
      case '/rooms':
        host = true;
        policy = data!['policy'] as String;
        return {'room': room(), 'token': 't'};
      case '/rooms/r1/policy':
        policy = data!['policy'] as String;
        return {'room': room()};
      case '/rooms/r1/start':
        phase = 'playing';
        return {'room': room()};
      case '/rooms/r1/messages' || '/rooms/r1':
        return {
          'seq': seq, 'closed': false, 'room': room(), 'command': command,
          'messages': [
            for (final m in data?['messages'] as List? ?? const [])
              if (m['type'] == 'ping') {'type': 'pong', 'client_sent_at': m['client_sent_at'], 'server_received_at': m['client_sent_at'], 'server_sent_at': m['client_sent_at']},
          ],
        };
    }
    return {};
  }

  int count(String path) => asked.where((a) => a.$2 == path).length;
}

void main() {
  late _Hub hub;
  late SiloWatchPartyManager party;

  setUpAll(() async {
    if (_shots == null) return;
    final root = Platform.environment['FLUTTER_ROOT'];
    for (final (family, path) in [
      ('Roboto', '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      if (!File(path).existsSync()) continue;
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    party = SiloWatchPartyManager(_Player());
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(UserPreferences(store))
      ..registerSingleton<ServerRepository>(_Servers())
      ..registerSingleton<SessionRepository>(_Session())
      ..registerSingleton<MediaServerClient>(_Client())
      ..registerSingleton<SiloWatchPartyManager>(party);
    hub = _Hub();
    FluxerGroup.send = hub.call;
    FluxerGroup.remember('s1:u', {'public': true});
  });
  tearDown(() async {
    party.leave();
    FluxerGroup.available.value = const {};
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    await GetIt.instance.reset();
  });

  Future<GoRouter> open(WidgetTester tester, InterfaceLayout layout, Size size, String route) async {
    PlatformDetection.setInterfaceLayout(layout);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('Inicio'))),
        GoRoute(path: '/home', builder: (_, _) => const Scaffold(body: Text('Inicio'))),
        GoRoute(path: FluxerGroupScreen.route, builder: (_, _) => const FluxerGroupScreen()),
        GoRoute(path: FluxerGroupCodeScreen.route, builder: (_, s) => FluxerGroupCodeScreen(code: s.uri.queryParameters['code'])),
        GoRoute(path: FluxerGroupNewScreen.route, builder: (_, s) => FluxerGroupNewScreen(itemId: s.uri.queryParameters['item'], serverId: s.uri.queryParameters['server'])),
        GoRoute(path: FluxerGroupRoomScreen.route, builder: (_, s) => FluxerGroupRoomScreen(code: s.uri.queryParameters['code'])),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(RepaintBoundary(
      key: _boundary,
      child: MaterialApp.router(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ));
    unawaited(router.push(route));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));
    return router;
  }

  Future<void> close(WidgetTester tester) async {
    party.leave();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));
  }

  final screens = [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.desktop, const Size(1280, 720), TargetPlatform.linux),
    (InterfaceLayout.phone, const Size(393, 851), TargetPlatform.android),
  ];

  test('solo lo tiene quien diga el Hub', () {
    expect(FluxerGroup.offered, isTrue);
    expect(FluxerGroup.canCreatePublic, isTrue);
    FluxerGroup.remember('s1:u', {'public': false});
    expect(FluxerGroup.canCreatePublic, isFalse);
    FluxerGroup.remember('s1:u', null);
    expect(FluxerGroup.offered, isFalse);
  });

  test('nunca se llama fiesta', () {
    final s = FluxerStrings.forLanguage('es');
    for (final kind in WatchPartyToastKind.values) {
      expect(groupToastText(s, WatchPartyToast(kind, name: 'Ana', detail: '1:00'), 'host_only').toLowerCase(), isNot(contains('fiesta')));
    }
  });

  test('en una sala no sale la intro: descuadraría a los demás', () async {
    final movie = AggregatedItem(id: 'peli1', serverId: 's1', rawData: const {'Type': 'Movie'});
    expect(FluxerIntro.wanted(movie, Duration.zero), isTrue);
    await FluxerGroup.create(name: '', public: false, othersPause: false);
    expect(FluxerIntro.wanted(movie, Duration.zero), isFalse);
  });

  test('completa lo de esta app y no repite ni atrasa órdenes', () async {
    final backend = FluxerGroupBackend();
    final channel = await backend.connect('r1', 't') as FluxerGroupChannel;
    final got = <GroupJson>[];
    channel.messages.listen(got.add);
    GroupJson order(String id) => {'type': 'transport_command', 'command': {'command_id': id, 'action': 'play'}};
    channel.onDirect({'seq': 2, 'messages': [{'type': 'snapshot', 'room': {...hub.room(mine: false), 'host_member_id': 'd2'}}, order('a')]});
    await pumpEventQueue();
    final room = got.lastWhere((m) => m['type'] == 'snapshot')['room'] as Map;
    expect(room['self_member_id'], 'd1');
    expect(room['self_role'], 'guest');
    expect(room['self_can_control_transport'], isFalse);
    expect((room['members'] as List).where((m) => m['is_self'] == true).single['profile_id'], 'd1');

    got.clear();
    channel.onDirect({'seq': 2, 'messages': [order('a')]}); // repetido
    channel.onDirect({'seq': 3, 'messages': [{'type': 'removed', 'member_id': 'd3'}]}); // a otro
    await pumpEventQueue();
    expect(got, isEmpty);

    // Falta uno: se pide la sala entera.
    final before = hub.count('/rooms/r1');
    hub.seq = 5;
    hub.command = {'command_id': 'b', 'action': 'pause', 'by_display_name': 'Laura'};
    channel.onDirect({'seq': 5, 'messages': [order('b')]});
    await pumpEventQueue();
    expect(hub.count('/rooms/r1'), before + 1);
    expect(got.where((m) => m['type'] == 'transport_command'), hasLength(1));

    channel.onDirect({'seq': 6, 'messages': [{'type': 'removed', 'member_id': 'd1'}]});
    await pumpEventQueue();
    expect(got.last['type'], 'removed');
    await channel.close();
  });

  for (final (layout, size, platform) in screens) {
    final name = layout.name;
    final variant = TargetPlatformVariant.only(platform);

    testWidgets('las salas: solo las de lo que se puede ver ($name)', (tester) async {
      await open(tester, layout, size, FluxerGroupScreen.route);
      expect(find.text('Unirme con un código'), findsOneWidget);
      expect(find.text('Sala de Laura'), findsOneWidget);
      expect(find.text('En marcha · 42:00'), findsOneWidget);
      expect(find.text('De lo que no tiene'), findsNothing);
      await _shot(tester, '${name}_1_salas');
      await close(tester);
    }, variant: variant);

    testWidgets('con un código ($name)', (tester) async {
      await open(tester, layout, size, FluxerGroupCodeScreen.route);
      if (layout == InterfaceLayout.phone) {
        await tester.enterText(find.byType(TextField), '48271');
      } else {
        for (final key in [LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit8, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit7, LogicalKeyboardKey.digit1]) {
          await tester.sendKeyEvent(key);
        }
      }
      await tester.pump();
      await _shot(tester, '${name}_2_codigo');
      if (layout == InterfaceLayout.phone) {
        await tester.enterText(find.byType(TextField), '482715');
      } else {
        // Con la cruceta: el foco sale en el 5.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      }
      await settle(tester);
      expect(find.text('Noche de palomitas'), findsOneWidget);
      await _shot(tester, '${name}_3_encontrada');
      if (layout == InterfaceLayout.phone) {
        expect(find.text('Ver en la tele'), findsOneWidget);
        await tester.tap(find.text('Verla en este móvil'));
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      }
      await settle(tester);
      expect(find.text('Empezará cuando el anfitrión quiera'), findsOneWidget);
      expect(find.text('Salir de la sala'), findsOneWidget);
      expect(find.text('Empezar para todos'), findsNothing);
      await _shot(tester, '${name}_4_invitado');
      await close(tester);
    }, variant: variant);

    testWidgets('crear una sala ($name)', (tester) async {
      await open(tester, layout, size, '${FluxerGroupNewScreen.route}?item=peli1&server=s1');
      expect(find.text('Una película'), findsOneWidget);
      await _shot(tester, '${name}_5_crear');
      await tester.ensureVisible(find.text('Pública'));
      await tester.tap(find.text('Pública'));
      await tester.ensureVisible(find.text('Los demás pueden pausar'));
      await tester.tap(find.text('Los demás pueden pausar'));
      await tester.pump();
      final button = find.text('Crear sala').last;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await settle(tester);
      final sent = hub.asked.firstWhere((a) => a.$2 == '/rooms').$3!;
      expect(sent['public'], isTrue);
      expect(sent['policy'], 'guests_can_pause');
      expect((sent['content'] as Map)['item_id'], 'peli1');
      expect(find.text('482 715'), findsOneWidget);
      expect(find.text('Empezar para todos'), findsOneWidget);
      await _shot(tester, '${name}_6_sala');
      await close(tester);
    }, variant: variant);

    testWidgets('si la sala se cierra, se vuelve ($name)', (tester) async {
      await open(tester, layout, size, '${FluxerGroupRoomScreen.route}?code=482715');
      expect(find.text('Tu sala'), findsOneWidget);
      party.leave();
      await settle(tester);
      expect(find.text('Tu sala'), findsNothing);
      expect(find.text('Inicio'), findsOneWidget);
      await close(tester);
    }, variant: variant);

    testWidgets('el panel del reproductor ($name)', (tester) async {
      await FluxerGroup.create(name: '', public: false, othersPause: false);
      hub
        ..phase = 'playing'
        ..staged = false;
      await party.setGuestsCanPause(false);
      await open(tester, layout, layout == InterfaceLayout.phone ? const Size(851, 393) : size, '/home');
      unawaited(showFluxerGroupPanel(tester.element(find.text('Inicio'))));
      await settle(tester);
      expect(find.text('Laura'), findsOneWidget);
      await _shot(tester, '${name}_7_panel');
      if (layout == InterfaceLayout.tv) {
        // Con la cruceta se llega a lo último.
        for (var i = 0; i < 8; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump(const Duration(milliseconds: 200));
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await settle(tester);
        expect(find.text('Se cerrará para todos.'), findsOneWidget);
      }
      await close(tester);
    }, variant: variant);
  }
}
