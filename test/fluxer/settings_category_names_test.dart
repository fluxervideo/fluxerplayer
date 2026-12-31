// Ajustes: los nombres de las pestañas salen enteros aunque uno sea largo.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/ui/widgets/settings/settings_category_row.dart';
import 'package:moonfin/ui/widgets/sliding_pill_tabs.dart';

void main() {
  testWidgets('un nombre largo no se corta', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    late double wanted;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 640,
            child: Builder(builder: (context) {
              wanted = pillTextWidth(context, 'Mi cuenta Fluxer', SlidingPillTabs.labelStyle);
              return SettingsCategoryRow(
                labels: const ['Mi cuenta Fluxer', 'Cuenta', 'General', 'Apariencia'],
                selectedIndex: 0,
                onChanged: (_) {},
                focusNode: focus,
                onVerticalNavigation: (_) {},
              );
            }),
          ),
        ),
      ),
    ));
    expect(find.text('Cuenta'), findsOneWidget);
    expect(tester.getSize(find.text('Mi cuenta Fluxer')).width, greaterThanOrEqualTo(wanted - 0.5));
  });
}
