import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/models/media_bar_slide_item.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/setup/fluxer_setup_screen.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/media_bar_style.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/navigation/destinations.dart';
import 'package:moonfin/ui/screens/setup/setup_wizard_previews.dart';
import 'package:moonfin/ui/theme/app_theme_controller.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Con FLUXER_SHOTS=<carpeta> guarda cada paso como imagen.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump(const Duration(milliseconds: 400));
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  late UserPreferences prefs;

  setUpAll(() async {
    if (_shots == null) return;
    for (final (family, path) in [
      ('Montserrat', 'assets/fonts/Montserrat-Medium.ttf'),
      ('Montserrat', 'assets/fonts/Montserrat-ExtraBold.ttf'),
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? '/home/devilgaia/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      final bytes = File(path).readAsBytesSync();
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  setUp(() async {
    // Quien ya hizo el asistente anterior.
    SharedPreferences.setMockInitialValues({'fluxer_theme_picker_version': 5});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    FluxerGaming.available = true;
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(prefs);
  });
  tearDown(() async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    await GetIt.instance.reset();
  });

  test('en modo Gaming el menú va a la izquierda y el elegido se guarda', () async {
    await prefs.set(UserPreferences.navbarPosition, NavbarPosition.top);
    await prefs.set(FluxerGaming.preference, true);
    expect(prefs.get(UserPreferences.navbarPosition), NavbarPosition.left);
    expect(NavigationLayout.sanitizeNavbarPosition(NavbarPosition.top), NavbarPosition.left);
    expect(FluxerGaming.classicNavbar, NavbarPosition.top);
    await prefs.set(FluxerGaming.preference, false);
    expect(prefs.get(UserPreferences.navbarPosition), NavbarPosition.top);
  });

  testWidgets('quien se salta el asistente se queda en modo Gaming', (tester) async {
    final controller = AppThemeController.fromPreferences(prefs);
    addTearDown(controller.dispose);
    await tester.pumpWidget(AppThemeScope(
      controller: controller,
      child: MaterialApp.router(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          initialLocation: fluxerSetupPath,
          routes: [fluxerSetupRoute, GoRoute(path: Destinations.home, builder: (_, _) => const Text('inicio'))],
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.tap(find.text('Omitir y configurar con los valores recomendados'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('inicio'), findsOneWidget);
    expect(fluxerSetupRedirect(Destinations.home), isNull);
    expect(FluxerGaming.enabled, isTrue);
    expect(prefs.get(UserPreferences.navbarPosition), NavbarPosition.left);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  for (final (layout, size, platform) in [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.desktop, const Size(1280, 720), TargetPlatform.linux),
    (InterfaceLayout.phone, const Size(390, 844), TargetPlatform.android),
  ]) {
    testWidgets('el asistente se recorre entero y no vuelve a salir (${layout.name})', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SetupPreviewData.debugOverride = ValueNotifier([
        for (final (i, title) in ['Órbita', 'Nébula', 'El último tren', 'Aura', 'Sombra roja', 'Horizonte'].indexed)
          MediaBarSlideItem(itemId: '$i', serverId: 's', title: title, year: 2020 + i, itemType: i.isEven ? 'Movie' : 'Series'),
      ]);
      addTearDown(() => SetupPreviewData.debugOverride = null);
      expect(fluxerSetupRedirect(Destinations.home), fluxerSetupPath);

      final controller = AppThemeController.fromPreferences(prefs);
      addTearDown(controller.dispose);
      final router = GoRouter(
        initialLocation: fluxerSetupPath,
        routes: [fluxerSetupRoute, GoRoute(path: Destinations.home, builder: (_, _) => const Text('inicio'))],
      );
      await tester.pumpWidget(RepaintBoundary(
        key: _boundary,
        child: AppThemeScope(
          controller: controller,
          child: MaterialApp.router(
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
            locale: const Locale('es'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));

      Future<void> tap(String text) async {
        await tester.tap(find.text(text).last);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 500));
      }

      // El ratón marca como el teclado.
      Future<void> hover(Finder target) async {
        final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(target));
        await tester.pump(const Duration(milliseconds: 300));
        expect(Focus.of(tester.element(target)).hasPrimaryFocus, isTrue);
        await mouse.removePointer();
      }

      var step = 0;
      Future<void> shot() => _shot(tester, '${layout.name}_${step++}');
      await tester.pump(const Duration(seconds: 5));
      await shot();
      await tap('Empezar');
      if (layout == InterfaceLayout.phone) {
        // Elegir solo cambia la vista previa; el botón lo usa.
        await _shot(tester, 'phone_modo');
        expect(find.text('Usar «Modo Gaming»'), findsOneWidget);
        await tap('Modo clásico');
        expect(prefs.get(FluxerGaming.preference), isTrue);
        await tap('Superior');
        await _shot(tester, 'phone_modo_clasico');
        await tap('Usar «Modo clásico»');
        expect(prefs.get(FluxerGaming.preference), isFalse);
        expect(prefs.get(UserPreferences.navbarPosition), NavbarPosition.top);
        await _shot(tester, 'phone_tema');
        expect(find.text('Saltar y dejarlo por defecto'), findsOneWidget);
        await tester.tap(find.textContaining('Usar «'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 600));
        final before = prefs.get(UserPreferences.mediaBarMode);
        final other = MediaBarStyle.values.firstWhere((v) => v.name != before).label(AppLocalizations.of(tester.element(find.byType(Scaffold).first)));
        await _shot(tester, 'phone_destacados');
        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pump(const Duration(milliseconds: 500));
        await _shot(tester, 'phone_desplegable');
        await tap(other);
        expect(prefs.get(UserPreferences.mediaBarMode), before);
        await tap('Usar «$other»');
        expect(prefs.get(UserPreferences.mediaBarMode), isNot(before));
        for (var i = 0; i < 10 && find.text('Terminar').evaluate().isEmpty; i++) {
          await shot();
          await tap('Saltar y dejarlo por defecto');
        }
        await _shot(tester, 'phone_avisos');
        expect(find.text('Saltar y dejarlo por defecto'), findsNothing);
        await tap('Terminar');
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('inicio'), findsOneWidget);
        expect(fluxerSetupRedirect(Destinations.home), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
        return;
      }
      if (layout == InterfaceLayout.desktop) {
        await hover(find.text('Modo clásico'));
        await _shot(tester, 'desktop_hover');
        expect(prefs.get(FluxerGaming.preference), isTrue);
        await hover(find.text('Saltar y dejarlo por defecto'));
        await hover(find.text('Modo Gaming'));
      }
      await _shot(tester, '${layout.name}_modo');
      // El modo Gaming viene elegido; en el clásico se elige el menú.
      expect(find.text('Posición del menú en modo clásico'), findsNothing);
      await tester.ensureVisible(find.text('Modo clásico'));
      await tap('Modo clásico');
      expect(find.text('Posición del menú en modo clásico'), findsOneWidget);
      await shot();
      await tester.ensureVisible(find.text('Modo Gaming'));
      // Elegir ya guarda y pasa al siguiente paso.
      await tap('Modo Gaming');
      expect(prefs.get(FluxerGaming.preference), isTrue);
      expect(find.text('Modo clásico'), findsNothing);
      await shot();
      await tap('Volver');
      await tester.ensureVisible(find.text('Modo clásico'));
      await tap('Modo clásico');
      await tester.ensureVisible(find.text('Superior'));
      await tap('Superior');
      expect(prefs.get(UserPreferences.navbarPosition), NavbarPosition.top);
      expect(prefs.get(FluxerGaming.preference), isFalse);
      // El tema que ya tiene: lo acepta y sigue.
      await tester.ensureVisible(find.byKey(const ValueKey('fluxer')));
      await tester.tap(find.byKey(const ValueKey('fluxer')));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Elige tu tema'), findsNothing);
      await shot();
      final before = prefs.get(UserPreferences.mediaBarMode);
      final other = MediaBarStyle.values.firstWhere((v) => v.name != before);
      // Que la lista termine de ir a la opción puesta.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.byKey(ValueKey(other.name)));
      await tester.tap(find.byKey(ValueKey(other.name)));
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(prefs.get(UserPreferences.mediaBarMode), other.name);
      expect(find.byKey(ValueKey(other.name)), findsNothing);
      for (var i = 0; i < 10 && find.text('Terminar').evaluate().isEmpty; i++) {
        await shot();
        await tap('Saltar y dejarlo por defecto');
      }
      await shot();
      await tap('Terminar');
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('inicio'), findsOneWidget);
      expect(fluxerSetupRedirect(Destinations.home), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(platform));
  }
}
