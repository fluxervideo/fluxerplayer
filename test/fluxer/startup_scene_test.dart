import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/home/fluxer_startup_preload.dart';
import 'package:moonfin/fluxer/home/fluxer_startup_scene.dart';
import 'package:moonfin/fluxer/hub/fluxer_server_health.dart';
import 'package:moonfin/fluxer/update/fluxer_startup_update.dart';

/// Con FLUXER_SHOTS=carpeta guarda además cómo queda cada tamaño.
final _shots = Platform.environment['FLUXER_SHOTS'];

void main() {
  setUpAll(() async {
    if (_shots == null) return;
    final roboto = File('assets/fonts/Roboto-Regular.ttf');
    if (roboto.existsSync()) {
      await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(roboto.readAsBytesSync())))).load();
    }
  });

  tearDown(() {
    FluxerStartupLog.lines.value = const [];
    FluxerStartupPreload.countdown.value = null;
    FluxerServerHealth.startup.value = const [];
    FluxerHubHealth.startup.value = FluxerServerState.checking;
    FluxerStartupUpdate.canSkip.value = false;
  });

  for (final (name, size, dpr) in [
    ('tele', const Size(960, 540), 2.0),
    ('ordenador', const Size(1600, 900), 1.0),
    ('tumbado', const Size(740, 340), 2.0),
    ('vertical', const Size(390, 844), 2.0),
    ('pequeno', const Size(320, 568), 2.0),
  ]) {
    for (final skip in [false, true]) {
      testWidgets('cabe todo: $name${skip ? ' con «Entrar sin esperar»' : ''}', (tester) async {
        tester.view
          ..physicalSize = size * dpr
          ..devicePixelRatio = dpr;
        addTearDown(tester.view.reset);
        FluxerServerHealth.startup.value = const [
          (id: 'a', name: 'Fluxer Amber', state: FluxerServerState.ready),
          (id: 'b', name: 'Fluxer Beryl', state: FluxerServerState.checking),
          (id: 'n', name: 'Fluxer Negrite', state: FluxerServerState.down),
        ];
        FluxerHubHealth.startup.value = FluxerServerState.ready;
        FluxerStartupUpdate.canSkip.value = skip;
        FluxerStartupLog.stage.value = FluxerStartupStage.connecting;
        for (final line in ['Fluxer Amber: listo', 'Preparando las filas…', 'Seguir viendo: lista', 'Tema Navidad: listo', 'Carátulas: 12 de 31']) {
          FluxerStartupLog.add((_) => line);
        }
        final key = GlobalKey();
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('es'),
          supportedLocales: const [Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: RepaintBoundary(key: key, child: const Scaffold(body: FluxerStartupScene(fade: AlwaysStoppedAnimation(1)))),
        ));
        if (!skip) FluxerStartupPreload.countdown.value = (part: 0, since: DateTime.now(), done: false);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));

        expect(tester.takeException(), isNull);
        for (final text in ['Hub', 'Amber', 'Beryl', 'Negrite', 'Carátulas: 12 de 31']) {
          expect(find.text(text), findsOneWidget);
          final box = tester.getRect(find.text(text));
          expect((Offset.zero & size).contains(box.topLeft) && (Offset.zero & size).contains(box.bottomRight), isTrue, reason: text);
        }
        expect(find.byType(OutlinedButton), skip ? findsOneWidget : findsNothing);

        if (_shots != null) {
          final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: dpr);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$_shots/$name${skip ? '-boton' : ''}.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
      });
    }
  }
}
