import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/log_service.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/fluxer/hub/fluxer_report_dialog.dart';
import 'package:moonfin/fluxer/hub/fluxer_report_playback.dart';
import 'package:moonfin/fluxer/hub/fluxer_speed_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/playback/playback_network_stats.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:playback_core/playback_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session extends Fake implements SessionRepository {
  @override
  String? get activeServerId => 's';
  @override
  String? get activeUserId => 'u';
}

class _Log extends Fake implements LogService {
  @override
  bool get isEnabled => false;
}

class _Queue extends Fake implements QueueService {
  @override
  dynamic currentItem;
}

class _Manager extends Fake implements PlaybackManager {
  _Manager(this.queueService);

  final calls = <String>[];
  bool grouped = false;

  @override
  final QueueService queueService;
  @override
  bool get hasTransportInterceptor => grouped;
  @override
  bool get isStarting => false;
  @override
  Duration get currentPlaybackPosition => const Duration(minutes: 7);
  @override
  Future<bool> stopForBackground(dynamic expectedItem) async {
    calls.add('stop');
    return true;
  }

  @override
  Future<void> startQueuedPlayback({
    Duration startPosition = Duration.zero,
    bool enableDirectPlay = true,
    bool enableDirectStream = true,
    bool enableTranscoding = true,
    bool freshResolution = false,
    bool autoPlay = true,
  }) async => calls.add('start ${startPosition.inMinutes} $autoPlay');
}

/// El Hub y el servidor del vídeo, de mentira.
class _Hub implements HttpClientAdapter {
  final posts = <String, Map<String, dynamic>>{};
  String verdict = 'insufficient';
  bool blocked = false;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    final path = o.uri.path;
    if (path.endsWith('/video')) return ResponseBody.fromBytes(Uint8List(4000), 206);
    if (path.endsWith('/ping')) return ResponseBody.fromString('', 204);
    if (o.data is Map) posts[path.split('/app/').last] = (o.data as Map).cast<String, dynamic>();
    ResponseBody json(Object data, int status) => ResponseBody.fromString(jsonEncode(data), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
    if (path.endsWith('/reports')) return json({'ok': true, 'id': 9}, 201);
    if (path.endsWith('/result')) {
      return json({
        'id': 5, 'status': 'done', 'verdict': verdict, 'avg_mbps': 4.0, 'needed_mbps': 6.3, 'is_sample_video': false,
      }, 200);
    }
    if (blocked) return json({'message': 'Ya has hecho 5 pruebas hoy.'}, 429);
    return json({
      'test': {'id': 5}, 'video_url': 'https://v.example/video', 'ping_url': 'https://v.example/ping',
      'bytes': 4000, 'max_seconds': 10, 'window_ms': 250,
    }, 201);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const item = AggregatedItem(id: '500', serverId: 's', rawData: {'Name': 'Dune', 'Type': 'Movie'});
  late _Hub hub;
  late _Manager manager;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(UserPreferences(store))
      ..registerSingleton<SessionRepository>(_Session())
      ..registerSingleton<LogService>(_Log());
    FluxerHubClient.instance.forgetCachedTokens();
    await FluxerHubClient.instance.saveToken('t', serverId: 's', userId: 'u');
    hub = _Hub();
    FluxerHubClient.instance.debugAdapter = hub;
    FluxerSpeedTest.debugAdapter = hub;
    manager = _Manager(_Queue()..currentItem = item);
  });

  tearDown(() async {
    FluxerSpeedTest.debugAdapter = null;
    await GetIt.instance.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await settle(tester);
  }

  Future<void> open(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('es'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFluxerReportDialog(
              context,
              item,
              playback: FluxerReportPlayback(manager: manager, item: item, isOpen: () => true, player: const {'mbps': 3.9}),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tap(tester, 'abrir');
  }

  testWidgets('a low result is told and can be sent anyway', (tester) async {
    await open(tester);
    await tap(tester, 'Se corta o se para');
    await tap(tester, 'Enviar');
    expect(find.text('¿Comprobamos tu conexión?'), findsOneWidget);
    expect(hub.posts, isEmpty);

    await tap(tester, 'Hacer el test');
    expect(manager.calls, ['stop']);
    expect(hub.posts['connection-test'], containsPair('item_id', '500'));
    expect(hub.posts['connection-test'], containsPair('for_report', true));
    expect(find.text('A este aparato le llega poca velocidad'), findsOneWidget);
    expect(find.text('Te llegan 4.0 Mbps y este vídeo pide 6.3 Mbps.'), findsOneWidget);
    expect(find.text('Repetir'), findsOneWidget);

    await tap(tester, 'Enviar igualmente');
    expect(hub.posts['reports'], containsPair('connection_test_id', 5));
    expect(hub.posts['reports'], containsPair('player', {'mbps': 3.9}));
    expect(find.byType(AlertDialog), findsNothing);
    expect(manager.calls, ['stop', 'start 7 false']);
  });

  testWidgets('without the test it is sent as before and the video is left alone', (tester) async {
    await open(tester);
    await tap(tester, 'Enviar');
    await tap(tester, 'Enviar sin test');
    expect(hub.posts['reports'], isNot(contains('connection_test_id')));
    expect(find.byType(AlertDialog), findsNothing);
    expect(manager.calls, isEmpty);
  });

  testWidgets('a good result and a test that cannot run can both be sent', (tester) async {
    hub.verdict = 'plenty';
    await open(tester);
    await tap(tester, 'Enviar');
    await tap(tester, 'Hacer el test');
    expect(find.text('Tu conexión va bien'), findsOneWidget);
    expect(find.text('Repetir'), findsNothing);
    await tap(tester, 'Enviar');
    expect(hub.posts['reports'], containsPair('connection_test_id', 5));

    hub
      ..blocked = true
      ..posts.clear();
    await tester.pump(const Duration(seconds: 5));
    await tap(tester, 'abrir');
    await tap(tester, 'Enviar');
    await tap(tester, 'Hacer el test');
    expect(find.text('Ya has hecho 5 pruebas hoy.'), findsOneWidget);
    await tap(tester, 'Enviar igualmente');
    expect(hub.posts['reports'], isNot(contains('connection_test_id')));
  });

  testWidgets('other problems do not offer the test', (tester) async {
    await open(tester);
    await tap(tester, 'Se ve mal o pixelado');
    await tap(tester, 'Enviar');
    expect(hub.posts['reports'], containsPair('symptom', 'bad_quality'));
  });

  test('a shared session is not stopped', () async {
    manager.grouped = true;
    final playback = FluxerReportPlayback(manager: manager, item: item, isOpen: () => true);
    await playback.stopForTest();
    await playback.restore();
    expect(manager.calls, isEmpty);
  });

  test('the player speed is the average of the last seconds of that title', () {
    Object current = 'a';
    var bits = 4000000;
    final net = FluxerPlayerNet(
      read: () => PlaybackNetworkStats(bufferAhead: const Duration(seconds: 2), activityBitsPerSecond: bits, rebuffers: 3),
      item: () => current,
    );
    expect(net.snapshot(), isNull);
    net.sample();
    bits = 8000000;
    net.sample();
    expect(net.snapshot(), {'mbps': 6.0, 'seconds': 2, 'buffer_seconds': 2, 'rebuffers': 3});
    current = 'b';
    expect(net.snapshot(), isNull);
  });
}
