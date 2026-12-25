import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home.dart';
import 'package:moonfin/fluxer/home_new/fluxer_phone_menu.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_navbar.dart';
import 'package:moonfin/ui/widgets/focus/locked_focus_row.dart';
import 'package:moonfin/ui/widgets/left_sidebar.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/util/platform_detection.dart';

import '../ui/widgets/bottom_nav/bottom_nav_fakes.dart';

void main() {
  setUpAll(() async {
    final root = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    if (!Directory(root).existsSync()) return;
    Future<ByteData> read(String file) => File('$root/$file').readAsBytes().then(ByteData.sublistView);
    await (FontLoader('Roboto')
          ..addFont(read('Roboto-Regular.ttf'))
          ..addFont(read('Roboto-Medium.ttf'))
          ..addFont(read('Roboto-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')..addFont(read('MaterialIcons-Regular.otf'))).load();
  });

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

  for (final layout in [InterfaceLayout.desktop, InterfaceLayout.tv]) {
    testWidgets('en ${layout.name}, el inicio nuevo lleva el menú a la izquierda y se entra con el mando', (tester) async {
      await setUpBottomNav();
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      PlatformDetection.setInterfaceLayout(layout);
      PlatformDetection.setTvMode(layout == InterfaceLayout.tv);
      addTearDown(() => PlatformDetection.setTvMode(false));
      final content = FocusNode(debugLabel: 'contenido');
      addTearDown(content.dispose);
      final shot = GlobalKey();
      Future<void> save(String name) async {
        final dir = Platform.environment['NEW_HOME_SHOTS'];
        if (dir == null) return;
        await tester.runAsync(() async {
          final image = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      await tester.pumpWidget(RepaintBoundary(
        key: shot,
        child: MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: NavigationLayout(
              activeRoute: '/home',
              fluxerBare: true,
              child: LockedFocusRow<int>(
                items: const [0, 1],
                focusNode: content,
                height: 200,
                itemExtent: 200,
                hubKey: 'prueba',
                onLeftEdge: FluxerPhoneMenu.enterRail,
                itemBuilder: (_, item, _, _) => SizedBox(width: 200, child: Text('$item')),
              ),
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(BottomNavbar), findsNothing);
      expect(find.byType(LeftSidebar), findsOneWidget);
      content.requestFocus();
      await tester.pump(const Duration(milliseconds: 300));
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await press(LogicalKeyboardKey.arrowLeft);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'LeftSidebarHome');
      await save('menu-${layout.name}');
      await press(LogicalKeyboardKey.arrowRight);
      expect(content.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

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
