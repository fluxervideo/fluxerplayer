import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/fluxer/fluxer_config.dart';
import 'package:moonfin/fluxer/hub/fluxer_trouble.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:server_core/server_core.dart';

class _Client extends Mock implements MediaServerClient {}

/// Null: no responde.
class _Net implements HttpClientAdapter {
  _Net(this.hub, this.server);
  final int? hub;
  final int? server;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    final code = options.uri.toString().startsWith(fluxerHubUrl) ? hub : server;
    if (code == null) throw DioException.connectionError(requestOptions: options, reason: 'x');
    return ResponseBody.fromString('<html></html>', code);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('distingue sin internet de una actualización', () async {
    final client = _Client();
    when(() => client.baseUrl).thenReturn('https://media.example.test');
    GetIt.instance.registerSingleton<MediaServerClient>(client);
    addTearDown(GetIt.instance.reset);
    Future<FluxerTrouble> find(int? hub, int? server) {
      FluxerTrouble.debugAdapter = _Net(hub, server);
      return FluxerTrouble.find();
    }

    expect(await find(200, 200), FluxerTrouble.none);
    expect(await find(502, 200), FluxerTrouble.updating);
    expect(await find(503, null), FluxerTrouble.updating);
    expect(await find(null, 200), FluxerTrouble.updating);
    expect(await find(null, null), FluxerTrouble.offline);
  });

  group('la pantalla', () {
    late FluxerTrouble now;
    late int retries;
    final focus = FocusNode();

    setUp(() {
      retries = 0;
      FluxerTroubleView.debugReset();
      FluxerTrouble.debugFind = () async => now;
    });
    tearDown(() => FluxerTrouble.debugFind = null);

    Future<void> show(WidgetTester tester, {bool askFirst = false, Key? key}) async {
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: FluxerTroubleView(key: key, other: 'Otro fallo', askFirst: askFirst, focusNode: focus, onRetry: () => retries++, onLeave: () {}),
        ),
      ));
      focus.requestFocus();
      await tester.pump();
      await tester.pump();
    }

    testWidgets('actualizando: lo dice, espera y sigue sola', (tester) async {
      now = FluxerTrouble.updating;
      await show(tester);
      expect(find.textContaining('Estamos actualizando Fluxer'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(retries, 0);
      now = FluxerTrouble.offline;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.textContaining('No hay conexión a internet'), findsOneWidget);
      expect(focus.hasFocus, isTrue);
      now = FluxerTrouble.none;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(retries, 1);
    });

    testWidgets('en una partida, espera a que pulse Continuar', (tester) async {
      now = FluxerTrouble.updating;
      await show(tester, askFirst: true);
      now = FluxerTrouble.none;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(retries, 0);
      expect(focus.hasFocus, isTrue);
      await tester.tap(find.text('Continuar'));
      expect(retries, 1);
    });

    testWidgets('un corte suelto se reintenta una vez; si sigue, lo dice', (tester) async {
      now = FluxerTrouble.none;
      await show(tester, key: const ValueKey(1));
      expect(retries, 1);
      await show(tester, key: const ValueKey(2));
      expect(retries, 1);
      expect(find.text('Otro fallo'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });
  });
}
