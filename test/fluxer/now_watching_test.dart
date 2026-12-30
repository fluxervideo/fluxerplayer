import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/fluxer_strings.dart';
import 'package:moonfin/fluxer/player/fluxer_now_watching.dart';
import 'package:moonfin/l10n/app_localizations.dart';

void main() {
  final es = FluxerStrings.forLanguage('es');
  FluxerNowWatchingInfo? info(Map<String, dynamic> raw) =>
      FluxerNowWatchingInfo.of(AggregatedItem(id: '1', serverId: 's', rawData: raw), es);

  test('película: año y duración', () {
    final movie = info({'Name': 'La película', 'Type': 'Movie', 'ProductionYear': 2026, 'RunTimeTicks': 145 * 600000000})!;
    expect(movie.title, 'La película');
    expect(movie.detail, '2026 · 2 h 25 min');
    expect(info({'Name': 'X', 'RunTimeTicks': 120 * 600000000})!.detail, '2 h');
    expect(info({'Name': 'X', 'RunTimeTicks': 45 * 600000000})!.detail, '45 min');
    expect(info({'Name': 'X'})!.detail, '');
  });

  test('episodio: la serie de título', () {
    final raw = {'Name': 'Mucho tiempo', 'Type': 'Episode', 'SeriesName': 'La serie', 'ParentIndexNumber': 1, 'IndexNumber': 3};
    expect(info(raw)!.title, 'La serie');
    expect(info(raw)!.detail, 'T1 · E3 · Mucho tiempo');
    expect(info({...raw, 'IndexNumberEnd': 4})!.detail, 'T1 · E3-4 · Mucho tiempo');
    expect(info({...raw, 'ParentIndexNumber': 0})!.detail, 'E3 · Mucho tiempo');
  });

  test('descargado: el nombre guardado o el del archivo; la tele en directo, nada', () {
    expect(FluxerNowWatchingInfo.of('/a/b.mkv', es, offline: {'Name': 'Guardada'})!.title, 'Guardada');
    expect(FluxerNowWatchingInfo.of('/a/b.mkv', es)!.title, 'b.mkv');
    expect(info({'Name': 'La 1', 'Type': 'TvChannel'}), isNull);
    expect(FluxerNowWatchingInfo.of(null, es), isNull);
  });

  for (final (name, size, controls) in [
    ('tele', const Size(960, 540), false),
    ('ordenador-controles', const Size(1280, 720), true),
    ('movil', const Size(780, 360), true),
    ('movil-vertical', const Size(360, 780), false),
  ]) {
    testWidgets('cabe: $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final font = FontLoader('Urbanist')..addFont(rootBundle.load('assets/fonts/Urbanist-Variable.ttf'));
      await font.load();
      // Que llegue ya el aviso de letra nueva, y no con la prueba acabada.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      const data = FluxerNowWatchingInfo('Una película con un título larguísimo que no cabe en una línea ni de lejos', '2026 · 2 h 25 min');
      final key = GlobalKey();
      final logo = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 800, 200), const Radius.circular(40)), Paint()..color = Colors.white);
        final image = await recorder.endRecording().toImage(800, 200);
        final provider = MemoryImage((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        return provider;
      });
      Widget part(bool shade) => FluxerNowWatching(
            itemKey: 1,
            logo: logo,
            logoInset: name == 'tele' ? 0 : 56,
            info: data,
            playing: true,
            controlsUp: controls,
            controlsHeight: 110,
            shade: shade,
          );
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: RepaintBoundary(
          key: key,
          child: ColoredBox(color: const Color(0xFFB05A77), child: Stack(fit: StackFit.expand, children: [part(true), part(false)])),
        ),
      ));
      await tester.pump();
      await tester.runAsync(() => precacheImage(logo!, key.currentContext!));
      await tester.pump(const Duration(milliseconds: 900));
      final art = tester.getRect(find.byType(Image));
      expect(art.left, greaterThanOrEqualTo(controls ? 72 : 24));
      expect(art.width, greaterThan(100));
      expect(art.right, lessThan(size.width - 120));
      expect(art.bottom, lessThan(size.height * .3));
      final title = tester.getRect(find.text(data.title));
      expect(title.left, greaterThanOrEqualTo(24));
      expect(title.right, lessThanOrEqualTo(size.width));
      expect(title.top, greaterThan(size.height * .4));
      final shots = Platform.environment['FLUXER_SHOTS'];
      if (shots != null) {
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/nw-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
