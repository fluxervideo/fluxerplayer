import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home.dart';
import 'package:moonfin/fluxer/home_new/fluxer_phone_menu.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_navbar.dart';
import 'package:moonfin/ui/widgets/left_sidebar.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/util/platform_detection.dart';

import '../ui/widgets/bottom_nav/bottom_nav_fakes.dart';

void main() {
  setUp(() => FluxerGaming.available = true);
  tearDown(() async {
    FluxerGaming.available = false;
    await tearDownBottomNav();
  });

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
    // Elegido a la izquierda: el desplegable, sin los botones de abajo.
    await prefs.set(FluxerPhoneMenu.preference, NavbarPosition.left);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BottomNavbar), findsNothing);
    expect(find.byType(LeftSidebar), findsOneWidget);
    expect(inset, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('el menú se elige solo en el móvil y con el inicio nuevo', (tester) async {
    final (:prefs, playback: _) = await setUpBottomNav();
    expect(NavigationLayout.sanitizeNavbarPosition(NavbarPosition.top), NavbarPosition.bottom);
    await prefs.set(FluxerPhoneMenu.preference, NavbarPosition.left);
    expect(NavigationLayout.sanitizeNavbarPosition(NavbarPosition.top), NavbarPosition.left);
    await prefs.set(FluxerPhoneMenu.preference, NavbarPosition.bottom);
    await FluxerNewHome.toggle();
    expect(NavigationLayout.sanitizeNavbarPosition(NavbarPosition.top), NavbarPosition.left);
    await FluxerNewHome.toggle();
    PlatformDetection.setInterfaceLayout(InterfaceLayout.desktop);
    expect(FluxerPhoneMenu.offered, isFalse);
    expect(NavigationLayout.sanitizeNavbarPosition(NavbarPosition.bottom), NavbarPosition.left);
  });
}
