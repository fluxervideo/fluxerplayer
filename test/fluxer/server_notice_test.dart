import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/fluxer/server_message/fluxer_server_message.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/navigation/app_router.dart';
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

  for (final size in [tv, const Size(390, 844), const Size(844, 390)]) {
    testWidgets('el aviso sale arriba, no quita el foco y se va solo ($size)', (tester) async {
      await open(tester, size);
      bool? seen;
      showFluxerNotice(title: 'Reinicio', text: long).then((v) => seen = v);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('Reinicio')).dy, lessThan(60));
      expect(behind.first.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(behind.last.hasPrimaryFocus, isTrue);
      expect(seen, isNull);

      await tester.pump(fluxerNoticeDuration(long));
      await tester.pumpAndSettle();
      expect(find.text('Reinicio'), findsNothing);
      expect(seen, isTrue);
    });
  }

  testWidgets('si otro aviso ocupa su sitio, no cuenta como visto', (tester) async {
    await open(tester, tv);
    bool? seen;
    showFluxerNotice(title: 'Reinicio', text: long).then((v) => seen = v);
    await tester.pump();
    showFluxerServerMessage(header: 'Otro', text: 'otro');
    await tester.pump(const Duration(milliseconds: 300));
    expect(seen, isFalse);
    expect(find.text('Reinicio'), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('Otro'), findsNothing);
  });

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
