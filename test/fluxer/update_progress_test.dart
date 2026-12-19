import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/update/fluxer_update_progress.dart';

Widget _wrap(Widget child) => MaterialApp(
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData.dark(),
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            child: SizedBox(
              width: 460,
              child: AlertDialog(title: const Text('Descargando la versión 2.1.0'), content: SizedBox(width: 420, child: child)),
            ),
          ),
        ),
      ),
    );

void main() {
  const mb = 1024 * 1024;
  testWidgets('con diferencias: tres partes y el texto de MB', (tester) async {
    await tester.pumpWidget(_wrap(const FluxerUpdateProgress(progress: 0.6, total: 69 * mb, patch: (44 * mb, 25 * mb))));
    expect(find.text('Ya en tu aparato'), findsOneWidget);
    expect(find.text('15 de 25 MB'), findsOneWidget);
    expect(find.text('10 MB'), findsOneWidget);
  });

  testWidgets('sin diferencias: dos partes', (tester) async {
    await tester.pumpWidget(_wrap(const FluxerUpdateProgress(progress: 0.25, total: 68 * mb)));
    expect(find.text('Ya en tu aparato'), findsNothing);
    expect(find.text('17 de 68 MB'), findsOneWidget);
  });

  testWidgets('preparando la instalación', (tester) async {
    await tester.pumpWidget(_wrap(const FluxerUpdateProgress(progress: 1, total: 69 * mb, patch: (44 * mb, 25 * mb), applying: true)));
    expect(find.text('Preparando la instalación…'), findsOneWidget);
  });
}
