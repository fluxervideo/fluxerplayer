import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/sagas/fluxer_saga_list_view.dart';
import 'package:moonfin/fluxer/sagas/fluxer_saga_watched.dart';
import 'package:moonfin/fluxer/sagas/fluxer_sagas.dart';
import 'package:moonfin/fluxer/widgets/fluxer_menu_line.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/focus/context_action.dart';

/// Con la variable FLUXER_SHOTS (una carpeta) guarda las capturas.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/saga_watched_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

AggregatedItem _item(String id, String name, int year, {bool series = false, bool seen = false}) =>
    AggregatedItem(id: id, serverId: 's', rawData: {
      'Id': id,
      'Name': name,
      'Type': series ? 'Series' : 'Movie',
      'ProductionYear': year,
      'UserData': {'Played': seen},
    });

List<AggregatedItem> _saga() => [
      _item('1', 'La primera', 1999, seen: true),
      _item('2', 'La segunda', 2002),
      _item('3', 'La serie', 2010, series: true),
      for (var i = 4; i < 16; i++) _item('$i', 'Entrega $i', 2010 + i),
    ];

Widget _app(Widget child) => RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );

void main() {
  setUpAll(() async {
    final flutter = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    for (final (family, file) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
      final font = File('$flutter/$file');
      if (font.existsSync()) await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())))).load();
    }
  });

  void screen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<bool?> Function() dialog(WidgetTester tester, {required Future<List<AggregatedItem>?> Function() load, Future<void> Function(AggregatedItem)? mark}) {
    return () => showDialog<bool>(
          context: tester.element(find.byType(Scaffold)),
          builder: (_) => FluxerSagaWatchedDialog(name: 'Saga de prueba', load: load, mark: mark),
        );
  }

  for (final size in const [Size(1280, 720), Size(960, 540), Size(390, 844), Size(844, 390)]) {
    testWidgets('pregunta con los nombres y los años, y las marca: $size', (tester) async {
      screen(tester, size);
      final marked = <String>[];
      await tester.pumpWidget(_app(const SizedBox()));
      final result = dialog(tester, load: () async => _saga(), mark: (item) async => marked.add(item.id))();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _shot(tester, '${size.width.toInt()}');
      expect(find.text('¿Seguro que has visto todas estas películas y series?'), findsOneWidget);
      expect(find.text('La segunda (2002)', findRichText: true), findsOneWidget);
      // La que ya estaba vista no sale.
      expect(find.text('La primera (1999)', findRichText: true), findsNothing);
      await tester.tap(find.text('Sí, marcar como vistas'));
      await tester.pumpAndSettle();
      expect(marked, [for (var i = 2; i < 16; i++) '$i']);
      expect(await result, isTrue);
      expect(find.text('14 marcadas como vistas.'), findsOneWidget);
    });
  }

  testWidgets('de entrada está en Cancelar, y no marca nada', (tester) async {
    screen(tester, const Size(1280, 720));
    final marked = <String>[];
    await tester.pumpWidget(_app(const SizedBox()));
    final result = dialog(tester, load: () async => _saga(), mark: (item) async => marked.add(item.id))();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(await result, isFalse);
    expect(marked, isEmpty);
  });

  testWidgets('con el mando: baja la lista y marca', (tester) async {
    screen(tester, const Size(960, 540));
    final marked = <String>[];
    await tester.pumpWidget(_app(const SizedBox()));
    final result = dialog(tester, load: () async => _saga(), mark: (item) async => marked.add(item.id))();
    await tester.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(find.text('Entrega 15 (2025)', findRichText: true), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(await result, isTrue);
    expect(marked, hasLength(14));
  });

  testWidgets('si alguna falla, lo dice y se reintenta solo esa', (tester) async {
    screen(tester, const Size(1280, 720));
    final marked = <String>[];
    var broken = true;
    await tester.pumpWidget(_app(const SizedBox()));
    final result = dialog(tester, load: () async => _saga(), mark: (item) async {
      if (item.id == '5' && broken) throw Exception('sin red');
      marked.add(item.id);
    })();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, marcar como vistas'));
    await tester.pumpAndSettle();
    expect(find.text('Esta no se ha podido marcar. ¿Lo intentamos otra vez?'), findsOneWidget);
    expect(find.text('Entrega 5 (2015)', findRichText: true), findsOneWidget);
    expect(find.text('Entrega 6 (2016)', findRichText: true), findsNothing);
    marked.clear();
    broken = false;
    await tester.tap(find.text('Sí, marcar como vistas'));
    await tester.pumpAndSettle();
    expect(marked, ['5']);
    expect(await result, isTrue);
  });

  testWidgets('todo visto, o sin poder leerla', (tester) async {
    screen(tester, const Size(1280, 720));
    await tester.pumpWidget(_app(const SizedBox()));
    dialog(tester, load: () async => [_item('1', 'La primera', 1999, seen: true)])();
    await tester.pumpAndSettle();
    expect(find.text('Ya lo tienes todo visto.'), findsOneWidget);
    expect(find.text('Sí, marcar como vistas'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    dialog(tester, load: () async => throw Exception('sin red'))();
    await tester.pumpAndSettle();
    expect(find.text('Sí, marcar como vistas'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el menú de una saga: abrir, marcar o cerrarlo', (tester) async {
    screen(tester, const Size(1280, 720));
    var opened = 0;
    await tester.pumpWidget(_app(const SizedBox()));
    Future<bool> menu() => showFluxerSagaMenu(
          tester.element(find.byType(Scaffold)),
          name: 'Saga de prueba',
          onOpen: () => opened++,
          load: () async => _saga(),
        );
    var result = menu();
    await tester.pumpAndSettle();
    await _shot(tester, 'menu');
    await tester.tap(find.text('Abrir'));
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(await result, isFalse);
    expect(opened, 1);

    result = menu();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcar como vistas'));
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.byType(FluxerSagaWatchedDialog), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(await result, isFalse);

    result = menu();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(await result, isFalse);
    expect(opened, 1);
    expect(find.byType(FluxerSagaWatchedDialog), findsNothing);
  });

  testWidgets('una saga de Inicio: su menú, con lo de ordenar', (tester) async {
    screen(tester, const Size(1280, 720));
    final saga = AggregatedItem(id: '1', serverId: 's', rawData: {'Name': 'Saga de prueba', 'Type': 'Movie', 'FluxerSaga': true, 'FluxerSagaId': 7});
    expect(isFluxerSaga(saga), isTrue);
    expect(isFluxerSaga(_item('1', 'La primera', 1999)), isFalse);
    var arranged = 0;
    await tester.pumpWidget(_app(const SizedBox()));
    final result = showFluxerSagaItemMenu(
      tester.element(find.byType(Scaffold)),
      saga.rawData,
      onOpen: () {},
      extra: [ItemContextAction(icon: Icons.swap_vert_rounded, label: 'Ordenar', onSelect: () async => arranged++)],
    );
    await tester.pumpAndSettle();
    expect(find.text('Saga de prueba'), findsOneWidget);
    expect(find.text('Marcar como vistas'), findsOneWidget);
    // Una línea lo separa de lo de la saga.
    final line = tester.getCenter(find.byType(FluxerMenuLine)).dy;
    expect(line, inInclusiveRange(tester.getBottomLeft(find.text('Marcar como vistas')).dy, tester.getTopLeft(find.text('Ordenar')).dy));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(await result, isFalse);
    expect(arranged, 1);
  });

  testWidgets('en la lista de una saga: botón derecho, tecla de menú y OK mantenido', (tester) async {
    screen(tester, const Size(1280, 720));
    final log = <String>[];
    FluxerSagaPart part(int id, {bool available = true}) => FluxerSagaPart(
          tmdbId: id,
          title: 'Entrega $id',
          year: 2000 + id,
          overview: null,
          posterUrl: null,
          status: available ? FluxerSagaStatus.available : FluxerSagaStatus.missing,
          package: null,
          current: false,
          isSeries: false,
          seasons: null,
          backdropUrl: null,
          item: available ? _item('$id', 'Entrega $id', 2000 + id) : null,
        );
    final parts = [part(1), part(2), part(3, available: false)];
    await tester.pumpWidget(_app(FluxerSagaListView(
      saga: FluxerSaga(id: 1, name: 'Saga', overview: null, position: 1, total: 3, parts: parts, requests: FluxerSagaRequests(3)),
      onBack: () {},
      onOpen: (p) => log.add('open ${p.tmdbId}'),
      onPlay: (p) => log.add('play ${p.tmdbId}'),
      onMenu: (p) => log.add('menu ${p.tmdbId}'),
    )));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(seconds: 1));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(log, ['menu 1', 'menu 1', 'open 1']);
    log.clear();
    await tester.tap(find.textContaining('Entrega 2').last, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Entrega 3').last, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(log, ['menu 2', 'open 3']);
  });
}
