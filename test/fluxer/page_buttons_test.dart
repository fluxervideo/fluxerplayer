import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/home_new/fluxer_phone_menu.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/ui/navigation/route_lifecycle_observer.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_navbar.dart';
import 'package:moonfin/ui/widgets/left_sidebar.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/util/platform_detection.dart';

import '../ui/widgets/bottom_nav/bottom_nav_fakes.dart';

const _back = Key('fluxer_page_back');
const _home = Key('fluxer_page_home');

Widget _page(String name, {bool visible = true, bool scrolls = false}) => Scaffold(
      body: NavigationLayout(
        activeRoute: name == 'home' ? '/home' : null,
        fluxerBare: name == 'home',
        showBackButton: visible,
        child: ListView(
          padding: const EdgeInsets.only(top: 100),
          children: [
            for (var row = 0; row < (scrolls ? 12 : 2); row++)
              Row(children: [
                for (var i = 0; i < 2; i++)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: SizedBox(
                      height: 100,
                      child: TextButton(autofocus: row == 1 && i == 0, onPressed: () {}, child: Text('$name $row$i')),
                    ),
                  ),
              ]),
          ],
        ),
      ),
    );

void main() {
  // Con la letra de verdad: la de las pruebas es más ancha y el menú no cabe.
  setUpAll(() async {
    final root = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    if (!Directory(root).existsSync()) return;
    Future<ByteData> read(String file) => File('$root/$file').readAsBytes().then(ByteData.sublistView);
    await (FontLoader('Roboto')
          ..addFont(read('Roboto-Regular.ttf'))
          ..addFont(read('Roboto-Medium.ttf'))
          ..addFont(read('Roboto-Bold.ttf')))
        .load();
  });

  setUp(() => FluxerGaming.available = true);
  tearDown(() async {
    FluxerGaming.available = false;
    PlatformDetection.setTvMode(false);
    await tearDownBottomNav();
  });

  Future<GoRouter> open(WidgetTester tester, InterfaceLayout layout) async {
    if (layout == InterfaceLayout.phone) {
      usePhoneView(tester);
    } else {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    PlatformDetection.setInterfaceLayout(layout);
    PlatformDetection.setTvMode(layout == InterfaceLayout.tv);
    final router = GoRouter(
      initialLocation: '/home',
      observers: [routeLifecycleObserver],
      routes: [
        for (final name in ['home', 'uno', 'dos', 'oculta', 'larga'])
          GoRoute(path: '/$name', builder: (_, _) => _page(name, visible: name != 'oculta', scrolls: name == 'larga')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: ThemeData(fontFamily: 'Roboto'),
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ));
    await tester.pump(const Duration(seconds: 1));
    return router;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  String at(GoRouter router) => router.routerDelegate.currentConfiguration.last.matchedLocation;
  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
  bool onText(WidgetTester tester, String text) =>
      Focus.of(tester.element(find.text(text))).hasPrimaryFocus;

  testWidgets('en el ordenador, el menú solo en Inicio; en las demás, casita y luego también flecha', (tester) async {
    await setUpBottomNav();
    final router = await open(tester, InterfaceLayout.desktop);
    expect(find.byType(LeftSidebar), findsOneWidget);
    expect(find.byKey(_home), findsNothing);

    router.push('/uno');
    await settle(tester);
    expect(find.byType(LeftSidebar), findsNothing);
    expect(find.byKey(_home), findsOneWidget);
    expect(find.byKey(_back), findsNothing);

    router.push('/dos');
    await settle(tester);
    expect(find.byKey(_home), findsOneWidget);
    await tester.tap(find.byKey(_back));
    await settle(tester);
    expect(at(router), '/uno');

    router.push('/dos');
    await settle(tester);
    await tester.tap(find.byKey(_home));
    await settle(tester);
    expect(at(router), '/home');
    expect(find.byType(LeftSidebar), findsOneWidget);
    await close(tester);
  });

  testWidgets('con el mando, subir lleva a los botones y nunca al menú', (tester) async {
    await setUpBottomNav();
    final router = await open(tester, InterfaceLayout.tv);
    router.push('/uno');
    await settle(tester);
    router.push('/dos');
    await settle(tester);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await settle(tester);
    }

    expect(onText(tester, 'dos 10'), isTrue);
    // A la izquierda no hay nada.
    await press(LogicalKeyboardKey.arrowLeft);
    expect(onText(tester, 'dos 10'), isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    expect(onText(tester, 'dos 00'), isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    expect(focused(), 'FluxerPageBack');
    await press(LogicalKeyboardKey.arrowUp);
    expect(focused(), 'FluxerPageBack');
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused(), 'FluxerPageHome');
    await press(LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'FluxerPageBack');
    await press(LogicalKeyboardKey.arrowDown);
    expect(onText(tester, 'dos 00'), isTrue);
    // Las pantallas que piden el menú: también a los botones.
    NavigationLayout.focusNavbar();
    await settle(tester);
    expect(focused(), 'FluxerPageBack');
    await press(LogicalKeyboardKey.select);
    expect(at(router), '/uno');
    NavigationLayout.focusNavbar();
    await settle(tester);
    expect(focused(), 'FluxerPageHome');
    await press(LogicalKeyboardKey.select);
    expect(at(router), '/home');
    // Y en Inicio, otra vez el menú.
    NavigationLayout.focusNavbar();
    await settle(tester);
    expect(focused(), 'LeftSidebarHome');
    await close(tester);
  });

  testWidgets('escondidos no cogen el foco, y al bajar en la tele se van', (tester) async {
    await setUpBottomNav();
    final router = await open(tester, InterfaceLayout.tv);
    router.push('/oculta');
    await settle(tester);
    NavigationLayout.focusNavbar();
    await settle(tester);
    expect(onText(tester, 'oculta 10'), isTrue);
    expect(LeftSidebar.isFocusedNotifier.value, isFalse);

    router.go('/larga');
    await settle(tester);
    double shown() => tester
        .widget<AnimatedOpacity>(find.ancestor(of: find.byKey(_home), matching: find.byType(AnimatedOpacity)).first)
        .opacity;
    expect(shown(), 1);
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(400);
    await settle(tester);
    expect(shown(), 0);
    NavigationLayout.focusNavbar();
    await settle(tester);
    expect(shown(), 1);
    await close(tester);
  });

  testWidgets('en el móvil, con el menú a la izquierda igual; con los botones de abajo, siguen en todas', (tester) async {
    final (:prefs, playback: _) = await setUpBottomNav();
    await prefs.set(FluxerPhoneMenu.preference, NavbarPosition.left);
    final router = await open(tester, InterfaceLayout.phone);
    expect(find.byType(LeftSidebar), findsOneWidget);
    router.push('/uno');
    await settle(tester);
    expect(find.byType(LeftSidebar), findsNothing);
    expect(find.byKey(_home), findsOneWidget);
    await prefs.set(FluxerPhoneMenu.preference, NavbarPosition.bottom);
    await settle(tester);
    expect(find.byType(BottomNavbar), findsOneWidget);
    expect(find.byKey(_home), findsNothing);
    await close(tester);
  });
}
