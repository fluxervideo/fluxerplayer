import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/hub/fluxer_subscription_card.dart';

import '../ui/widgets/bottom_nav/bottom_nav_fakes.dart';

/// Una cuenta que lleva otra persona no enseña recargar, planes ni «Mi cuenta».
void main() {
  setUp(setUpBottomNav);
  tearDown(() async {
    FluxerSubscriptionCard.debugMe = null;
    await tearDownBottomNav();
  });

  Future<void> show(WidgetTester tester, {required bool managed, required bool compact}) async {
    FluxerSubscriptionCard.debugMe = {
      'plan': {'name': 'Prueba', 'status': 'active', 'is_trial': true},
      'customer': {'managed_account': managed, 'balance': managed ? null : 3},
    };
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: SingleChildScrollView(child: FluxerSubscriptionCard(compact: compact, serverId: 's', userId: 'u'))),
    ));
    await tester.pump();
  }

  for (final compact in [false, true]) {
    testWidgets('sin pagos si la lleva otra persona (compacta: $compact)', (tester) async {
      await show(tester, managed: true, compact: compact);
      expect(find.text('Prueba'), findsOneWidget);
      expect(find.text('Recargar saldo'), findsNothing);
      expect(find.text('Elegir plan'), findsNothing);
      expect(find.text('Mi cuenta'), findsNothing);
      expect(find.textContaining('quien te dio el acceso'), findsOneWidget);
    });

    testWidgets('las demás siguen igual (compacta: $compact)', (tester) async {
      await show(tester, managed: false, compact: compact);
      expect(find.text('Recargar saldo'), findsOneWidget);
      expect(find.textContaining('elige un plan'), findsOneWidget);
    });
  }
}
