import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_watcher.dart';
import 'package:moonfin/fluxer/server_message/fluxer_server_message.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/navigation/app_router.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final behind = [FocusNode(debugLabel: 'a'), FocusNode(debugLabel: 'b')];

  setUp(() async {
    await GetIt.instance.reset();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
  });

  tearDown(() => GetIt.instance.reset());

  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: appRouter.routerDelegate.navigatorKey,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('es')],
      // Como en app.dart: los avisos van en una capa por encima del navegador.
      builder: (_, child) => Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
      home: Scaffold(
        body: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final node in behind) TextButton(focusNode: node, onPressed: () {}, child: Text(node.debugLabel!)),
          ],
        ),
      ),
    ));
    behind.first.requestFocus();
    await tester.pumpAndSettle();
  }

  const tv = Size(1150, 647);
  final long = 'Vamos a reiniciar el servidor para instalar mejoras. ' * 7;

  Future<FluxerNoticeResult?> Function() show(String text) {
    FluxerNoticeResult? seen;
    showFluxerNotice(title: 'Reinicio', text: text).then((v) => seen = v);
    return () async => seen;
  }

  for (final size in [tv, const Size(390, 844), const Size(844, 390)]) {
    testWidgets('sin tocar nada sale arriba y se va solo a los 10 s ($size)', (tester) async {
      await open(tester, size);
      final seen = show(long);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('Reinicio')).dy, lessThan(60));
      expect(behind.first.hasPrimaryFocus, isTrue);
      expect(await seen(), isNull);

      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Reinicio'), findsNothing);
      expect(await seen(), FluxerNoticeResult.expired);
    });
  }

  testWidgets('al tocarlo se abre entero', (tester) async {
    await open(tester, const Size(390, 844));
    final seen = show(long);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Entendido'), findsOneWidget);
    expect(await seen(), isNull);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(await seen(), FluxerNoticeResult.read);
  });

  group('en la tele', () {
    setUp(() => PlatformDetection.setTvMode(true));
    tearDown(() => PlatformDetection.setTvMode(false));

    testWidgets('OK lo abre entero, OK lo cierra y el mando vuelve a su sitio', (tester) async {
      await open(tester, tv);
      final seen = show(long);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(behind.first.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.text('Entendido'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.text('Reinicio'), findsNothing);
      expect(await seen(), FluxerNoticeResult.read);
      expect(behind.first.hasPrimaryFocus, isTrue);
    });

    testWidgets('una flecha devuelve el mando a la pantalla de detrás', (tester) async {
      await open(tester, tv);
      show(long);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(behind.first.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(behind.last.hasPrimaryFocus, isTrue);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(behind.last.hasPrimaryFocus, isTrue);
    });

    testWidgets('si se va solo, el mando vuelve a su sitio', (tester) async {
      await open(tester, tv);
      show(long);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Reinicio'), findsNothing);
      expect(behind.first.hasPrimaryFocus, isTrue);
    });
  });

  testWidgets('si otro aviso ocupa su sitio, no cuenta como visto', (tester) async {
    await open(tester, tv);
    FluxerNoticeResult? seen;
    showFluxerNotice(title: 'Reinicio', text: long).then((v) => seen = v);
    await tester.pump();
    showFluxerServerMessage(header: 'Otro', text: 'otro');
    await tester.pump(const Duration(milliseconds: 300));
    expect(seen, FluxerNoticeResult.notShown);
    expect(find.text('Reinicio'), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('Otro'), findsNothing);
  });

  for (final globalId in [null, 7]) {
    final notice = {'key': 'aviso-1', 'global_id': globalId, 'title': 'Reinicio', 'body': 'texto'};

    testWidgets('si se va solo sale 3 veces y ya no más (global: $globalId)', (tester) async {
      await open(tester, tv);
      final prefs = await SharedPreferences.getInstance();
      final told = <int>[];
      // El Hub deja de mandar el global cuando se le dice que ya está visto.
      Future<void> check() => FluxerHubWatcher.showNotices(prefs, [if (told.isEmpty) notice], (id) async => told.add(id));
      for (var i = 1; i <= 3; i++) {
        expect(told, isEmpty);
        check();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Reinicio'), findsOneWidget, reason: 'vez $i');
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
      }
      expect(told, globalId == null ? isEmpty : [7]);
      check();
      await tester.pumpAndSettle();
      expect(find.text('Reinicio'), findsNothing);
    });

    testWidgets('si lo cierra no vuelve a salir (global: $globalId)', (tester) async {
      await open(tester, tv);
      final prefs = await SharedPreferences.getInstance();
      final told = <int>[];
      Future<void> check() => FluxerHubWatcher.showNotices(prefs, [if (told.isEmpty) notice], (id) async => told.add(id));
      check();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(told, globalId == null ? isEmpty : [7]);
      check();
      await tester.pumpAndSettle();
      expect(find.text('Reinicio'), findsNothing);
    });
  }

  testWidgets('en la tarjeta, las flechas no salen a la pantalla de detrás', (tester) async {
    await open(tester, tv);
    bool? acted;
    showFluxerCard(title: 'Tu plan', text: 'Caduca pronto', actionLabel: 'Renovar')!.then((v) => acted = v);
    await tester.pumpAndSettle();

    bool outside() => behind.any((n) => n.hasFocus);
    for (final key in [
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowLeft,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(outside(), isFalse, reason: key.keyLabel);
    }

    // La pantalla de detrás pide el foco: vuelve a la tarjeta.
    behind.last.requestFocus();
    await tester.pumpAndSettle();
    expect(outside(), isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(acted, isTrue);
    expect(find.text('Tu plan'), findsNothing);
    expect(behind.first.hasPrimaryFocus, isTrue);
  });
}
