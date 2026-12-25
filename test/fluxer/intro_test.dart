import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/intro/fluxer_intro.dart';
import 'package:moonfin/fluxer/intro/fluxer_intro_painter.dart';
import 'package:moonfin/fluxer/intro/fluxer_intro_view.dart';
import 'package:playback_core/playback_core.dart';

/// Con FLUXER_SHOTS=carpeta guarda además varios momentos del dibujo.
final _shots = Platform.environment['FLUXER_SHOTS'];

AggregatedItem _item(String type) => AggregatedItem(id: '1', serverId: 's', rawData: {'Id': '1', 'Type': type});

void main() {
  test('solo películas y episodios desde el principio', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(FluxerIntro.wanted(_item('Movie'), Duration.zero), isTrue);
    expect(FluxerIntro.wanted(_item('Episode'), Duration.zero), isTrue);
    expect(FluxerIntro.wanted(_item('Movie'), const Duration(minutes: 3)), isFalse);
    expect(FluxerIntro.wanted(_item('Trailer'), Duration.zero), isFalse);
    expect(FluxerIntro.wanted(_item('TvChannel'), Duration.zero), isFalse);
    expect(FluxerIntro.wanted('/archivo.mkv', Duration.zero), isFalse);
  });

  group('en pantalla', () {
    late PlaybackManager manager;
    late int keys;

    Future<FluxerIntroHold> open(WidgetTester tester) async {
      manager = PlaybackManager();
      FluxerIntro.install(manager);
      keys = 0;
      await tester.pumpWidget(MaterialApp(
        home: Focus(
          autofocus: true,
          onKeyEvent: (_, _) {
            keys++;
            return KeyEventResult.handled;
          },
          child: const Stack(children: [FluxerIntroView()]),
        ),
      ));
      await tester.pump();
      final hold = manager.fluxerIntro!(_item('Movie'), Duration.zero)!;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      return hold;
    }

    Future<void> run(WidgetTester tester, double seconds) async {
      for (var i = 0; i < seconds * 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('espera al vídeo y acaba cuando está', (tester) async {
      final hold = await open(tester);
      expect(find.byType(CustomPaint), findsWidgets);
      await run(tester, 8);
      expect(hold.ended, isFalse);
      hold.ready();
      await run(tester, 0.6);
      expect(hold.ended, isTrue);
      expect(FluxerIntro.current.value, isNull);
    });

    testWidgets('con el vídeo listo dura lo suyo', (tester) async {
      final hold = await open(tester);
      hold.ready();
      await run(tester, 3.4);
      expect(hold.ended, isFalse);
      await run(tester, 0.6);
      expect(hold.ended, isTrue);
    });

    testWidgets('OK la salta sin llegar al reproductor', (tester) async {
      final hold = await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(hold.ended, isFalse);
      final before = keys;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      expect(hold.ended, isTrue);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(keys, before);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(keys, greaterThan(before));
    });

    testWidgets('volver llega al reproductor', (tester) async {
      final hold = await open(tester);
      final before = keys;
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(keys, greaterThan(before));
      hold.cancel();
      await tester.pump();
    });

    testWidgets('al salir de la pantalla no deja nada esperando', (tester) async {
      final hold = await open(tester);
      await tester.pumpWidget(const SizedBox());
      expect(hold.ended, isTrue);
      expect(FluxerIntro.views, 0);
      expect(manager.fluxerIntro!(_item('Movie'), Duration.zero), isNull);
    });
  });

  for (final (name, size, light) in [
    ('ancho', const Size(1280, 720), false),
    ('tele', const Size(1280, 720), true),
    ('vertical', const Size(390, 844), false),
  ]) {
    testWidgets('dibujo $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final time = ValueNotifier<FluxerIntroTime>((at: 0, waiting: 0));
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: CustomPaint(painter: FluxerIntroPainter(FluxerIntroArt(light: light), time), size: size),
      ));
      final watch = Stopwatch()..start();
      for (final at in [0.6, 1.0, 1.4, 1.75, 2.0, 2.6, 3.0, 3.3, 4.15]) {
        time.value = (at: at, waiting: 0);
        await tester.pump();
        expect(tester.takeException(), isNull);
        if (_shots == null) continue;
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_shots/$name-$at.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
      debugPrint('$name ${watch.elapsedMilliseconds} ms');
    });
  }
}
