import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_navbar.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';

import '../ui/widgets/bottom_nav/bottom_nav_fakes.dart';

void main() {
  tearDown(tearDownBottomNav);

  testWidgets('en el móvil, el inicio nuevo lleva los botones de abajo aunque el menú esté a la izquierda', (tester) async {
    final (:prefs, playback: _) = await setUpBottomNav(style: BottomNavbarStyle.strip);
    await prefs.set(UserPreferences.navbarPosition, NavbarPosition.left);
    usePhoneView(tester);
    var inset = 0.0;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: NavigationLayout(
          activeRoute: '/home',
          fluxerBare: true,
          child: Builder(builder: (context) {
            inset = bottomContentInset(context);
            return const SizedBox.expand();
          }),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BottomNavbar), findsOneWidget);
    expect(inset, greaterThan(40));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
