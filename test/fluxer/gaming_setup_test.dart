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
import 'package:moonfin/fluxer/home_new/fluxer_home_arrange.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_order_list.dart';
import 'package:moonfin/fluxer/home_new/fluxer_page_menu.dart';
import 'package:moonfin/fluxer/home_new/fluxer_phone_menu.dart';
import 'package:moonfin/fluxer/ads/fluxer_banners.dart';
import 'package:moonfin/fluxer/screensaver/fluxer_screensaver.dart';
import 'package:moonfin/fluxer/setup/fluxer_setup_screen.dart';
import 'package:moonfin/l10n/app_localizations.dart';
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

/// Las filas que manda el Hub.
Map<String, dynamic> _hub() => {
      'rows': [
        for (final (key, kind, type, name) in const [
          ('media-bar', 'moonfin', 'mediaBar', 'Tendencias'),
          ('resume', 'moonfin', 'resume', 'Continuar viendo'),
          ('recommended', 'recommended', null, 'Recomendado para ti'),
          ('profile', 'profile', null, 'Avatar y logros'),
          ('play', 'play', null, 'Sorpréndeme y Quiz'),
          ('shortcuts', 'shortcuts', null, 'Accesos directos'),
          ('genre-tiles', 'genres', null, 'Géneros'),
          ('platforms', 'platforms', null, 'Plataformas'),
        ])
          {
            'key': key,
            'kind': kind,
            'moonfin_type': type,
            'name': name,
            'style': <String, dynamic>{},
            'locks': {'remove': key == 'profile', 'move': false, 'style': false},
          },
      ],
      'catalog': const [],
      'all_style': const {'type': 'carousel'},
    };

void main() {
  late UserPreferences prefs;

  // La letra de verdad: con la de las pruebas, cada una es un cuadrado.
  setUpAll(() async {
    for (final (family, path) in [
      ('Montserrat', 'assets/fonts/Montserrat-Medium.ttf'),
      ('Montserrat', 'assets/fonts/Montserrat-ExtraBold.ttf'),
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      if (_shots != null) ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? '/home/devilgaia/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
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
    FluxerHomeArrange.debugData = _hub();
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(prefs);
  });
  tearDown(() async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    FluxerHomeArrange.debugData = null;
    FluxerHomeArrange.debugSave = null;
    await GetIt.instance.reset();
  });

  test('avatar y logros están siempre, con el menú a la izquierda', () async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.desktop);
    await prefs.set(UserPreferences.navbarPosition, NavbarPosition.top);
    expect(FluxerGaming.enabled, isTrue);
    expect(FluxerPageMenu.home, NavbarPosition.left);
    // Las demás pantallas no lo llevan: se colocan con sitio arriba.
    expect(prefs.get(UserPreferences.navbarPosition), NavbarPosition.top);
    expect(NavigationLayout.sanitizeNavbarPosition(NavbarPosition.left), NavbarPosition.top);
  });

  test('a quien ya hizo el anterior le vuelve a salir una vez', () async {
    for (final (shown, home) in [(5, true), (7, true), (12, true), (13, false)]) {
      SharedPreferences.setMockInitialValues({'fluxer_theme_picker_version': shown});
      final store = PreferenceStore();
      await store.init();
      GetIt.instance
        ..unregister<UserPreferences>()
        ..registerSingleton<UserPreferences>(UserPreferences(store));
      expect(fluxerSetupRedirect(Destinations.home), home ? fluxerSetupPath : isNull, reason: '$shown');
    }
    // En un servidor que no es de Fluxer no hay nada que ordenar.
    SharedPreferences.setMockInitialValues({'fluxer_theme_picker_version': 13, 'fluxer_setup_home_pending': true});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance
      ..unregister<UserPreferences>()
      ..registerSingleton<UserPreferences>(UserPreferences(store));
    FluxerHomeArrange.debugData = null;
    expect(fluxerSetupRedirect(Destinations.home), isNull);
  });

  for (final (shown, label) in [(0, 'Dejarlo por defecto'), (12, 'Dejarlo como lo tengo')]) {
  testWidgets('quien se salta el asistente no cambia nada («$label»)', (tester) async {
    await prefs.set(Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0), shown);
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
    await tester.tap(find.text(label));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('inicio'), findsOneWidget);
    expect(fluxerSetupRedirect(Destinations.home), isNull);
    expect(FluxerGaming.enabled, isTrue);
    expect(prefs.get(UserPreferences.navbarPosition), NavbarPosition.bottom);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
  }

  // Con las cuatro preguntas: a la vista sin
  // desplazarse, también en pantallas pequeñas y con la letra grande.
  for (final (layout, size, text) in [
    (InterfaceLayout.tv, const Size(960, 540), 1.0),
    (InterfaceLayout.desktop, const Size(1280, 720), 1.0),
    (InterfaceLayout.desktop, const Size(1000, 560), 1.0),
    (InterfaceLayout.phone, const Size(390, 844), 1.0),
    (InterfaceLayout.phone, const Size(360, 640), 1.0),
    (InterfaceLayout.phone, const Size(360, 740), 1.3),
  ]) {
    testWidgets('actualizaciones y avisos cabe entero (${layout.name} ${size.width.toInt()}x${size.height.toInt()}, letra $text)', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      debugFluxerSetupUpdates = true;
      addTearDown(() => debugFluxerSetupUpdates = false);
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final controller = AppThemeController.fromPreferences(prefs);
      addTearDown(controller.dispose);
      await tester.pumpWidget(RepaintBoundary(
        key: _boundary,
        child: AppThemeScope(
          controller: controller,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
            locale: const Locale('es'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: GoRouter(
              initialLocation: fluxerSetupPath,
              routes: [fluxerSetupRoute, GoRoute(path: Destinations.home, builder: (_, _) => const Text('inicio'))],
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(seconds: 5));
      Future<void> tap(String label) async {
        await tester.tap(find.text(label).last);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tap('Personalizar');
      for (var i = 0; i < 10 && find.text('Terminar').evaluate().isEmpty; i++) {
        await tap(find.text('Dejarlo así').evaluate().isEmpty ? 'Saltar y dejarlo por defecto' : 'Dejarlo así');
      }
      final options = ['Automáticas', 'A mano', 'Versiones beta', 'Banners de Fluxer'];
      final end = tester.getTopLeft(find.text('Terminar')).dy;
      for (final option in options) {
        expect(find.text(option), findsOneWidget);
        expect(tester.getBottomLeft(find.text(option)).dy, lessThan(end));
      }
      final scroll = tester.state<ScrollableState>(find.ancestor(of: find.text('A mano'), matching: find.byType(Scrollable)).first).position;
      expect(scroll.maxScrollExtent, 0);
      // De una a otra de lado; los demás, un interruptor.
      final auto = find.byKey(const ValueKey('auto_install'));
      expect(tester.widget<FluxerSetupLine>(auto).selected, 0);
      await tap('A mano');
      expect(tester.widget<FluxerSetupLine>(auto).selected, 1);
      if (layout == InterfaceLayout.tv) {
        Focus.of(tester.element(find.text('A mano'))).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        expect(tester.widget<FluxerSetupLine>(auto).selected, 0);
      }
      await tap('Versiones beta');
      expect(tester.widget<FluxerSetupLine>(find.byKey(const ValueKey('beta'))).selected, 1);
      expect(tester.takeException(), isNull);
      await _shot(tester, 'avisos_${layout.name}_${size.width.toInt()}x${size.height.toInt()}');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  for (final saverOn in [true, false]) {
    testWidgets('quien ya lo tenía todo elegido lo encuentra marcado y al aceptar sigue igual (salvapantallas ${saverOn ? 'encendido' : 'apagado'})', (tester) async {
      PlatformDetection.setInterfaceLayout(InterfaceLayout.phone);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await prefs.set(FluxerPhoneMenu.preference, NavbarPosition.left);
      await prefs.set(UserPreferences.seasonalSurprise, UserPreferences.seasonalSakura);
      await prefs.set(FluxerScreensaver.preference, FluxerScreensaver.digitalClock);
      await prefs.set(UserPreferences.screensaverEnabled, saverOn);
      await prefs.set(FluxerBanners.preference, false);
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
      Future<void> tap(Finder what) async {
        await tester.tap(what.last);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tap(find.text('Personalizar'));
      final theme = controller.pickedThemeId;
      await tap(find.text('Dejarlo así'));
      await tap(find.text('Usar «A la izquierda»'));
      await tap(find.text('Terminar'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('inicio'), findsOneWidget);
      expect(controller.pickedThemeId, theme);
      expect(prefs.get(FluxerPhoneMenu.preference), NavbarPosition.left);
      expect(prefs.get(UserPreferences.seasonalSurprise), UserPreferences.seasonalSakura);
      expect(prefs.get(FluxerScreensaver.preference), FluxerScreensaver.digitalClock);
      expect(prefs.get(UserPreferences.screensaverEnabled), saverOn);
      expect(prefs.get(FluxerBanners.preference), isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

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
            debugShowCheckedModeBanner: false,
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
      await tap('Personalizar');
      final phone = layout == InterfaceLayout.phone;

      // Inicio: primero cómo está, y ordenarlo es aparte.
      expect(find.text('Así es tu Inicio'), findsOneWidget);
      expect(find.byType(FluxerHomeOrderList), findsNothing);
      await _shot(tester, '${layout.name}_inicio');
      await tap('Personalizar filas de Inicio');
      expect(find.byType(FluxerHomeOrderList), findsOneWidget);
      await _shot(tester, '${layout.name}_inicio_ordenar');
      expect(tester.takeException(), isNull);
      final list = tester.widget<FluxerHomeOrderList>(find.byType(FluxerHomeOrderList));
      if (layout == InterfaceLayout.tv) {
        String? focus() => FocusManager.instance.primaryFocus?.debugLabel;
        Future<void> press(LogicalKeyboardKey key) async {
          await tester.sendKeyEvent(key);
          await tester.pump(const Duration(milliseconds: 300));
        }

        // Se empieza en la lista, y se sale por la derecha sin recorrerla.
        expect(focus(), 'fluxer_setup_order');
        await press(LogicalKeyboardKey.arrowRight);
        await press(LogicalKeyboardKey.arrowRight);
        await press(LogicalKeyboardKey.arrowRight);
        expect(focus(), 'fluxer_setup_order_done');
        list.focusNode.requestFocus();
        await tester.pump();
        await press(LogicalKeyboardKey.arrowLeft);
        await press(LogicalKeyboardKey.arrowLeft);
        await press(LogicalKeyboardKey.select);
        await press(LogicalKeyboardKey.arrowDown);
        await press(LogicalKeyboardKey.select);
        // El estilo ocupa el sitio de la lista: se ve al pasar y, si no se elige, vuelve.
        await press(LogicalKeyboardKey.arrowRight);
        await press(LogicalKeyboardKey.select);
        await _shot(tester, 'tv_inicio_estilo');
        final before = list.draft.unit('media-bar')!.style;
        await press(LogicalKeyboardKey.arrowDown);
        expect(list.draft.unit('media-bar')!.style, isNot(before));
        await press(LogicalKeyboardKey.arrowLeft);
        expect(list.draft.unit('media-bar')!.style, before);
        expect(focus(), 'fluxer_setup_order');
      } else {
        list.draft.move('media-bar', 1);
        await tester.pump(const Duration(milliseconds: 300));
        // El estilo se elige en el sitio de la lista.
        await tester.tap(find.descendant(of: find.byKey(const ValueKey('resume')), matching: find.byIcon(Icons.palette_outlined)));
        await tester.pump(const Duration(milliseconds: 500));
        await _shot(tester, '${layout.name}_inicio_estilo');
        await tap('Carrusel');
        expect(list.draft.unit('resume')!.style, {'type': 'carousel'});
        await tester.tap(find.byIcon(Icons.arrow_back_rounded).last);
        await tester.pump(const Duration(milliseconds: 500));
        expect(list.draft.unit('resume')!.style, {'type': 'carousel'});
        expect(find.byKey(const ValueKey('media-bar')), findsOneWidget);
      }
      await tap('Listo');
      expect(find.byType(FluxerHomeOrderList), findsNothing);
      Map<String, dynamic>? sent;
      FluxerHomeArrange.debugSave = (body) async => null;
      await tap('Guardar y seguir');
      // Si falla, no pasa de paso.
      expect(find.text('Guardar y seguir'), findsOneWidget);
      FluxerHomeArrange.debugSave = (body) async => sent = body;
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 1));
      await tap('Guardar y seguir');
      expect([for (final row in sent!['rows'] as List) row['key']].take(2), ['resume', 'media-bar']);
      expect(find.text('Guardar y seguir'), findsNothing);
      // El menú, solo en el móvil.
      expect(find.text('Elige tu menú'), phone ? findsOneWidget : findsNothing);
      if (phone) {
        await _shot(tester, 'phone_menu_abajo');
        await tap('A la izquierda');
        await _shot(tester, 'phone_menu_izquierda');
        await tap('Usar «A la izquierda»');
        expect(FluxerPhoneMenu.position, NavbarPosition.left);
      }
      if (layout == InterfaceLayout.desktop) await hover(find.text('Terminar'));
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
