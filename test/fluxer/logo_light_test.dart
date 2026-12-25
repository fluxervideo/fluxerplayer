import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/player/fluxer_logo_light.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/playback/player_loading_overlay.dart';

void main() {
  testWidgets('al cargar, el logo con la luz y el texto en su idioma', (tester) async {
    Widget app(String label, {bool? text}) => MaterialApp(
          locale: const Locale('es'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Material(child: PlayerLoadingOverlay(label: label, customShowText: text)),
        );
    await tester.pumpWidget(app(streamLoadingLabel));
    await tester.pump();
    expect(find.byType(FluxerLogoLight), findsOneWidget);
    expect(find.text('CARGANDO VÍDEO…'), findsOneWidget);
    await tester.pumpWidget(app(streamLoadingLabel, text: false));
    expect(find.byType(Text), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dibujo', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: const ColoredBox(color: Color(0xFF080808), child: Padding(padding: EdgeInsets.all(20), child: FluxerLogoLight(size: 300))),
        ),
      ),
    ));
    final shots = Platform.environment['FLUXER_SHOTS'];
    for (final ms in [300, 1250]) {
      await tester.pump(Duration(milliseconds: ms));
      expect(tester.takeException(), isNull);
      if (shots == null) continue;
      await tester.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/luz-$ms.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
    await tester.pumpWidget(const SizedBox());
  });
}
