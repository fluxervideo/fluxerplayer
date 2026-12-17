import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/widgets/fluxer_version_label.dart';

void main() {
  Widget app(String version) => MaterialApp(
    home: Scaffold(body: FluxerVersionLabel(version: version, color: Colors.white)),
  );

  testWidgets('a beta shows its number in a badge', (tester) async {
    await tester.pumpWidget(app('1.9.0-beta.5'));
    expect(find.text('v1.9.0'), findsOneWidget);
    expect(find.text('BETA 5'), findsOneWidget);
  });

  testWidgets('a stable version has no badge', (tester) async {
    await tester.pumpWidget(app('1.9.0'));
    expect(find.text('v1.9.0'), findsOneWidget);
    expect(find.textContaining('BETA'), findsNothing);
  });

  testWidgets('the beta notice takes the same space with the menu closed', (tester) async {
    Widget notice(bool expanded) => MaterialApp(
      home: Scaffold(body: Align(child: SizedBox(width: expanded ? 220 : 56, child: FluxerBetaNotice(expanded: expanded)))),
    );
    await tester.pumpWidget(notice(true));
    final height = tester.getSize(find.byType(FluxerBetaNotice)).height;
    expect(find.byIcon(Icons.science_outlined), findsOneWidget);
    await tester.pumpWidget(notice(false));
    expect(tester.getSize(find.byType(FluxerBetaNotice)).height, height);
    expect(tester.takeException(), isNull);
  });
}
