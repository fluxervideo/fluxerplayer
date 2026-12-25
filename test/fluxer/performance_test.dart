import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/performance/fluxer_performance.dart';
import 'package:moonfin/fluxer/performance/fluxer_performance_run.dart';
import 'package:moonfin/fluxer/performance/fluxer_performance_screen.dart';
import 'package:moonfin/fluxer/performance/fluxer_performance_work.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

FluxerPerformanceResult _result({double frame = 13, double power = 1, int smooth = 97, bool? uhd = true}) =>
    FluxerPerformanceResult(frameMs: frame, smooth: smooth, cpu: 700 * power, cpuAll: 2580 * power, memory: 3850 * power, uhd: uhd);

/// Con FLUXER_SHOTS=<carpeta> guarda las pantallas como imagen.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/performance_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Widget _app(Widget home) => RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('es'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.darkTheme,
        home: home,
      ),
    );

void main() {
  setUpAll(() async {
    if (_shots == null) return;
    for (final (family, path) in [
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? '/home/devilgaia/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
    }
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('la puntuación crece con el aparato y no tiene tope', () {
    expect(_result().score, closeTo(1000, 2));
    expect(_result(frame: 6.5, power: 2).score, closeTo(2000, 4));
    expect(_result(frame: 0.65, power: 20).score, closeTo(20000, 40));
    // Ir sobrado en una cosa no tapa lo demás.
    expect(_result(frame: 1.3).score, lessThan(3000));
    expect([for (final v in [90, 60, 59]) _result(smooth: v).smoothness], FluxerSmoothness.values);
    expect([fluxerScore(950), fluxerScore(12345), fluxerScore(1234567)], ['950', '12.345', '1.234.567']);
  });

  test('lo que cuesta cada imagen', () {
    expect(fluxerFrameCost(const []), isNull);
    final cost = fluxerFrameCost([
      for (var i = 0; i < 15; i++) (build: 90000, raster: 90000),
      for (var i = 0; i < 9; i++) (build: 2000, raster: 4000),
      (build: 2000, raster: 40000),
    ])!;
    expect(cost.ms, 6);
    expect(cost.smooth, 90);
  });

  test('los trabajos miden algo', () async {
    expect(await fluxerCpuTest(50), greaterThan(0));
    expect(await fluxerCpuAllTest(50, 2), greaterThan(0));
    expect(await fluxerMemoryTest(50), greaterThan(0));
  });

  testWidgets('se hace, enseña el resultado y recuerda el de la última vez', (tester) async {
    await tester.binding.setSurfaceSize(const Size(560, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final results = [_result(), null, _result(frame: 20, smooth: 40, uhd: null)];
    await tester.pumpWidget(_app(FluxerPerformanceScreen(run: (_) async => results.removeAt(0))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empezar'));
    await tester.pumpAndSettle();
    expect(find.text('La app va muy fluida'), findsOneWidget);
    expect(find.text('Puede con él'), findsOneWidget);
    await _shot(tester, 'result');
    expect(await FluxerPerformance.last(), _result().score);

    // Cancelado: se queda el de antes.
    await tester.tap(find.text('Hacer otra prueba'));
    await tester.pumpAndSettle();
    expect(find.text('El test no ha llegado al final.'), findsOneWidget);
    expect(find.text('La app va muy fluida'), findsOneWidget);

    await tester.tap(find.text('Hacer otra prueba'));
    await tester.pumpAndSettle();
    expect(find.text('A este aparato le cuesta'), findsOneWidget);
    expect(find.text('Vídeo 4K'), findsNothing);
    expect(find.text('La última vez: ${fluxerScore(_result().score)}'), findsOneWidget);
  });

  testWidgets('entero: calienta, mide y sin imágenes que contar acaba sin resultado', (tester) async {
    Object? result = 'sin acabar';
    await tester.pumpWidget(_app(Builder(
      builder: (context) => TextButton(onPressed: () async => result = await FluxerPerformanceRun.open(context), child: const Text('ir')),
    )));
    await tester.tap(find.text('ir'));
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(result, 'sin acabar');
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // En las pruebas no llegan las medidas de las imágenes.
    expect(result, isNull);
  });

  for (final (name, size) in const [('tele', Size(960, 540)), ('movil', Size(400, 860))]) {
    testWidgets('la escena se dibuja y volver la cancela ($name)', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Object? result = 'sin acabar';
      await tester.pumpWidget(_app(Builder(
        builder: (context) => TextButton(onPressed: () async => result = await FluxerPerformanceRun.open(context), child: const Text('ir')),
      )));
      await tester.tap(find.text('ir'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1300));
      expect(find.byType(FluxerPerformanceScene), findsOneWidget);
      await _shot(tester, 'scene_$name');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
