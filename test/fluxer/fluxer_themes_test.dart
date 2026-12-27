import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/data/models/media_bar_slide_item.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_arrange.dart';
import 'package:moonfin/fluxer/home_new/fluxer_home_order_list.dart';
import 'package:moonfin/fluxer/hub/fluxer_servers.dart';
import 'package:moonfin/fluxer/setup/fluxer_own_settings_screen.dart';
import 'package:moonfin/fluxer/setup/fluxer_setup_screen.dart';
import 'package:moonfin/ui/navigation/destinations.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin/fluxer/player/fluxer_logo_light.dart';
import 'package:moonfin/fluxer/player/fluxer_season_logo.dart';
import 'package:moonfin/fluxer/theme/fluxer_page_transition.dart';
import 'package:moonfin/fluxer/theme/fluxer_theme_picker.dart';
import 'package:moonfin/fluxer/sound/fluxer_sounds.dart';
import 'package:moonfin/fluxer/theme/fluxer_themes.dart';
import 'package:moonfin/fluxer/theme/fluxer_themes_section.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/setup/setup_wizard_previews.dart';
import 'package:moonfin/ui/theme/app_theme_controller.dart';
import 'package:moonfin/ui/widgets/playback/player_loading_overlay.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Con FLUXER_SHOTS=<carpeta> guarda las pantallas como imagen.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

class _Session extends Fake implements SessionRepository {
  @override
  String? activeServerId = 's';
  @override
  String? activeUserId = 'u';
}

Map<String, dynamic> _theme(String id, String name, Map<String, dynamic> options, {bool selectable = true}) => {
      'id': id,
      'name': name,
      'description': '',
      'selectable': selectable,
      'spec': {...ThemeRegistry.availableThemes['fluxer']!.toStoredJson(), 'id': id, 'displayName': name}..remove('layout'),
      'options': {'global': options, 'tv': <String, dynamic>{}, 'desktop': <String, dynamic>{}, 'mobile': <String, dynamic>{}},
    };

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.pump(const Duration(milliseconds: 500));
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  late UserPreferences prefs;
  final data = Preference<String>(key: 'fluxer_themes_data', defaultValue: '');

  Future<void> receive(String today, {String? birthday = '1988-02-29'}) => prefs.set(
        data,
        jsonEncode({
          'themes': [
            _theme('uno', 'Uno', {
              'seasonalSurprise': 'sakura',
              'seasonalDensity': 'heavy',
              'detailScreenStyle': 'frost',
              'homeRowsStyle': 'v1',
              'browsingBlur': '15',
              'pageTransition': 'slide',
              'navbarOpacity': 33,
              'opcionNueva': 'x',
              'menuSound': 'aun_no_existe',
            }),
            _theme('dos', 'Dos', {'seasonalSurprise': 'christmas', 'loadingImage': 'https://hub.example/a.webp', 'loadingAnimationImage': 'runner', 'loadingLogo': 'christmas', 'menuSound': 'christmas', 'loadingAnimationSize': 'large', 'showLoadingAnimationText': true}, selectable: today == 'uno'),
          ],
          'today': {'id': today, 'kind': 'default'},
          'birthday': birthday,
        }),
      );

  setUpAll(() async {
    if (_shots == null) return;
    for (final (family, path) in [
      ('Montserrat', 'assets/fonts/Montserrat-Medium.ttf'),
      ('Montserrat', 'assets/fonts/Montserrat-ExtraBold.ttf'),
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '/home/devilgaia/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'pref_last_server_id': 's', 'pref_last_user_id': 'u'});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<SessionRepository>(_Session())
      ..registerSingleton<PluginSyncService>(PluginSyncService(prefs, store));
    await FluxerServers.add('s');
  });
  tearDown(() async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    await FluxerThemes.choose('');
    await GetIt.instance.reset();
    FluxerThemes.resetForTest();
    FluxerHomeArrange.debugData = null;
    resetFluxerSetupForTest();
  });

  test('a quien ya hizo el asistente solo se le pregunta el cumpleaños, si falta', () async {
    FluxerThemes.restore();
    await prefs.set(Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0), 12);
    await prefs.set(Preference<bool>(key: 'fluxer_setup_home_pending', defaultValue: false), true);
    await receive('dos');
    // Con el inicio nuevo sale siempre, aunque aún no hayan llegado sus filas.
    expect(fluxerSetupRedirect(Destinations.home), fluxerSetupPath);
    await receive('dos', birthday: null);
    expect(fluxerSetupRedirect(Destinations.home), fluxerSetupPath);
  });

  for (final (layout, size, platform) in [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.phone, const Size(390, 844), TargetPlatform.android),
  ]) {
    testWidgets('el paso del cumpleaños (${layout.name})', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FluxerThemes.restore();
      await prefs.set(Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0), 12);
    await prefs.set(Preference<bool>(key: 'fluxer_setup_home_pending', defaultValue: false), true);
      await receive('dos', birthday: null);
      final controller = AppThemeController.fromPreferences(prefs);
      addTearDown(controller.dispose);
      await tester.pumpWidget(RepaintBoundary(
        key: _boundary,
        child: AppThemeScope(
          controller: controller,
          child: MaterialApp.router(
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
      // Primero espera a las filas del Inicio, que aquí no llegan.
      expect(find.text('¿Cuándo es tu cumpleaños?'), findsNothing);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('¿Cuándo es tu cumpleaños?'), findsOneWidget);
      await _shot(tester, 'cumple_${layout.name}');
      if (layout == InterfaceLayout.phone) {
        await tester.drag(find.text('1990'), const Offset(0, -120));
        await tester.drag(find.text('enero'), const Offset(0, -200));
      } else {
        await tester.tap(find.text('+').first);
        await tester.tap(find.text('−10'));
      }
      await tester.pumpAndSettle();
      await _shot(tester, 'cumple_${layout.name}_elegido');
      await tester.tap(find.text('Saltar y dejarlo para más tarde'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('inicio'), findsOneWidget);
      expect(fluxerSetupRedirect(Destinations.home), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(platform));
  }

  for (final arrive in [true, false]) {
    testWidgets('si solo falta ordenar Inicio, el asistente espera a las filas del Inicio (${arrive ? 'llegan' : 'no llegan'})', (tester) async {
      PlatformDetection.setInterfaceLayout(InterfaceLayout.phone);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FluxerThemes.restore();
      final version = Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0);
      final pending = Preference<bool>(key: 'fluxer_setup_home_pending', defaultValue: false);
      await prefs.set(version, 12);
      await prefs.set(pending, true);
      await receive('dos');
      expect(fluxerSetupRedirect(Destinations.home), fluxerSetupPath);
      final controller = AppThemeController.fromPreferences(prefs);
      addTearDown(controller.dispose);
      await tester.pumpWidget(AppThemeScope(
        controller: controller,
        child: MaterialApp.router(
          locale: const Locale('es'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: GoRouter(
            initialLocation: Destinations.home,
            redirect: (_, state) => fluxerSetupRedirect(state.uri.path),
            routes: [fluxerSetupRoute, GoRoute(path: Destinations.home, builder: (_, _) => const Text('inicio'))],
          ),
        ),
      ));
      Future<void> wait(int seconds) async {
        for (var i = 0; i < seconds * 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      await wait(2);
      expect(find.byType(FluxerSetupScreen), findsOneWidget);
      expect(find.byType(FluxerHomeOrderList), findsNothing);
      if (arrive) {
        FluxerHomeArrange.debugData = {
          'rows': [
            {'key': 'resume', 'kind': 'moonfin', 'moonfin_type': 'resume', 'name': 'Seguir viendo', 'style': <String, dynamic>{}, 'locks': <String, dynamic>{}},
          ],
          'catalog': const [],
          'all_style': const {'type': 'carousel'},
        };
        await wait(5);
        expect(find.byType(FluxerHomeOrderList), findsOneWidget);
        await tester.tap(find.text('Saltar y dejarlo por defecto'));
        await wait(1);
        expect(find.text('inicio'), findsOneWidget);
        expect(prefs.get(pending), isFalse);
      } else {
        // Entra igual, y queda pendiente para la próxima vez.
        await wait(12);
        expect(find.text('inicio'), findsOneWidget);
        expect(prefs.get(pending), isTrue);
        expect(fluxerSetupRedirect(Destinations.home), isNull);
        resetFluxerSetupForTest();
        expect(fluxerSetupRedirect(Destinations.home), fluxerSetupPath);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('a quien ya lo hizo en la versión anterior le sale entero', (tester) async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.phone);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FluxerThemes.restore();
    await prefs.set(Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0), 11);
    await receive('dos');
    FluxerHomeArrange.debugData = const {'rows': <dynamic>[]};
    expect(fluxerSetupRedirect(Destinations.home), fluxerSetupPath);
    final controller = AppThemeController.fromPreferences(prefs);
    addTearDown(controller.dispose);
    await tester.pumpWidget(AppThemeScope(
      controller: controller,
      child: MaterialApp.router(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(initialLocation: fluxerSetupPath, routes: [fluxerSetupRoute]),
      ),
    ));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    // La bienvenida, no directamente ordenar Inicio.
    expect(find.text('Empezar'), findsOneWidget);
    expect(find.byType(FluxerHomeOrderList), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('la pantalla de carga espera a las filas del Inicio, y si no llegan sigue', (tester) async {
    expect(FluxerHomeArrange.missing, isTrue);
    var done = false;
    unawaited(FluxerHomeArrange.waitForRows().then((_) => done = true));
    await tester.pump(const Duration(seconds: 1));
    expect(done, isFalse);
    FluxerHomeArrange.debugData = const {'rows': <dynamic>[]};
    await tester.pump(const Duration(milliseconds: 200));
    expect(done, isTrue);

    FluxerHomeArrange.debugData = null;
    done = false;
    unawaited(FluxerHomeArrange.waitForRows().then((_) => done = true));
    for (var i = 0; i < 52; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(done, isTrue);
  });

  testWidgets('repetir el asistente con el cumpleaños puesto lo recorre entero', (tester) async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.tv);
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FluxerThemes.restore();
    await prefs.set(Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0), 8);
    await receive('dos');
    final controller = AppThemeController.fromPreferences(prefs);
    addTearDown(controller.dispose);
    await tester.pumpWidget(AppThemeScope(
      controller: controller,
      child: MaterialApp.router(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(initialLocation: fluxerSetupPath, routes: [fluxerSetupRoute]),
      ),
    ));
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
    expect(find.text('¿Cuándo es tu cumpleaños?'), findsNothing);
    expect(find.byType(FluxerSetupScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('el tema va por encima de los ajustes, que vuelven al quitarlo', (tester) async {
    await prefs.set(UserPreferences.seasonalSurprise, 'snow');
    FluxerThemes.restore();
    final controller = AppThemeController.fromPreferences(prefs);
    addTearDown(controller.dispose);
    prefs.addListener(() => controller.refreshFromPreferences(prefs));
    final own = controller.pickedThemeId;
    await receive('dos');
    expect(prefs.get(UserPreferences.seasonalSurprise), 'snow');

    await FluxerThemes.choose('uno');
    await tester.pump();
    expect(controller.pickedThemeId, 'uno');
    expect(prefs.get(UserPreferences.seasonalSurprise), 'sakura');
    expect(prefs.get(UserPreferences.detailScreenStyle), DetailScreenStyle.frost);
    expect(prefs.get(UserPreferences.browsingBackgroundBlurAmount), 15);
    expect(prefs.get(UserPreferences.navbarOpacity), 33);
    expect(prefs.get(FluxerPageTransition.preference), FluxerPageTransition.slide);
    expect(FluxerThemes.own(() => prefs.get(UserPreferences.seasonalSurprise)), 'snow');

    // Lo cambiado a mano vale hasta que entre otro.
    await prefs.set(UserPreferences.seasonalSurprise, 'leaves');
    await prefs.set(UserPreferences.detailScreenStyle, DetailScreenStyle.modern);
    expect(prefs.get(UserPreferences.seasonalSurprise), 'leaves');
    expect(prefs.get(UserPreferences.detailScreenStyle), DetailScreenStyle.modern);
    await receive('uno');
    expect(prefs.get(UserPreferences.seasonalSurprise), 'leaves');

    // El dinámico sigue al día.
    await FluxerThemes.choose(FluxerThemes.dynamicId);
    expect(FluxerThemes.active?.id, 'uno');
    expect(prefs.get(UserPreferences.seasonalSurprise), 'sakura');
    await receive('dos');
    await tester.pump();
    expect(controller.pickedThemeId, 'dos');
    expect(prefs.get(UserPreferences.seasonalSurprise), 'christmas');
    expect(FluxerThemes.selectable.map((t) => t.id), ['uno']);

    // Uno de los normales lo quita y vuelve lo del usuario.
    await controller.applyThemeById(prefs, ThemeRegistry.glassId);
    await tester.pump();
    expect(FluxerThemes.active, isNull);
    expect(controller.pickedThemeId, ThemeRegistry.glassId);
    expect(prefs.get(UserPreferences.seasonalSurprise), 'snow');
    await FluxerThemes.choose('');
    await tester.pump();
    expect(controller.pickedThemeId, ThemeRegistry.glassId);
    expect(own, isNot(ThemeRegistry.glassId));
    await tester.pump(const Duration(seconds: 2));
  });

  test('el sonido de los menús es el del tema; si no lo conoce o se quita, el normal', () async {
    FluxerThemes.restore();
    await receive('dos');
    expect(FluxerThemes.menuSound, FluxerMenuSound.normal);
    await FluxerThemes.choose(FluxerThemes.dynamicId);
    expect(FluxerThemes.menuSound, FluxerMenuSound.christmas);
    await receive('uno');
    expect(FluxerThemes.menuSound, FluxerMenuSound.normal);
  });

  testWidgets('al cargar, el logo con la luz aunque el tema traiga otra imagen', (tester) async {
    FluxerThemes.restore();
    await receive('dos');
    await FluxerThemes.choose('dos');
    expect(prefs.get(UserPreferences.loadingAnimationSize), LoadingAnimationSize.large);
    expect(prefs.get(UserPreferences.showLoadingAnimationText), isFalse);
    await tester.pumpWidget(const MaterialApp(home: PlacedPlayerLoadingOverlay(label: streamLoadingLabel)));
    expect(tester.widget<FluxerLogoLight>(find.byType(FluxerLogoLight)).season, FluxerSeasonLogo.christmas);
    expect(find.byType(Text), findsNothing);
    await FluxerThemes.choose('');
    expect(FluxerThemes.loadingLogo, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  for (final (layout, size, platform) in [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.desktop, const Size(1280, 720), TargetPlatform.linux),
    (InterfaceLayout.phone, const Size(390, 844), TargetPlatform.android),
  ]) {
    testWidgets('elegir tema y Ajustes (${layout.name})', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SetupPreviewData.debugOverride = ValueNotifier([
        for (final (i, title) in ['Órbita', 'Nébula', 'El último tren', 'Aura', 'Sombra roja', 'Horizonte'].indexed)
          MediaBarSlideItem(itemId: '$i', serverId: 's', title: title, year: 2020 + i, itemType: i.isEven ? 'Movie' : 'Series'),
      ]);
      addTearDown(() => SetupPreviewData.debugOverride = null);
      FluxerThemes.restore();
      final real = Platform.environment['FLUXER_THEMES'];
      real == null ? await receive('dos') : await prefs.set(data, File(real).readAsStringSync());
      final controller = AppThemeController.fromPreferences(prefs);
      addTearDown(controller.dispose);
      prefs.addListener(() => controller.refreshFromPreferences(prefs));

      Future<void> show(Widget screen) async {
        await tester.pumpWidget(RepaintBoundary(
          key: _boundary,
          child: AppThemeScope(
            controller: controller,
            child: MaterialApp(
              theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
              locale: const Locale('es'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: screen,
            ),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 500));
      }

      Future<void> shot(String name) async {
        if (_shots == null) return;
        await tester.pump(const Duration(milliseconds: 500));
        await tester.runAsync(() async {
          final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_shots/temas_${layout.name}_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      bool? asIs;
      await show(FluxerThemePickerScreen(propose: true, timeline: const SizedBox(), onDone: (v) => asIs = v, onBack: () {}));
      if (layout == InterfaceLayout.phone) {
        // Se propone el dinámico, y elegir otro no lo pone.
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Usar «Dinámico»'), findsOneWidget);
        await shot('elegir');
        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Temas Fluxer'), findsOneWidget);
        await shot('desplegable');
        await tester.tap(find.text(FluxerThemes.selectable.first.name).last);
        await tester.pump(const Duration(milliseconds: 500));
        expect(asIs, isNull);
        expect(find.text('Usar «${FluxerThemes.selectable.first.name}»'), findsOneWidget);
        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Dinámico').last);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Usar «Dinámico»'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        await shot('pregunta');
        await tester.tap(find.text('Dejar como viene'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        expect(asIs, isTrue);
        expect(FluxerThemes.isDynamic, isTrue);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
        return;
      }
      expect(find.text('Temas Fluxer'), findsOneWidget);
      // El dinámico viene marcado y enfocado.
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Dinámico'), findsNWidgets(2));
      await shot('elegir');
      // Al enfocar uno (en el móvil, al pulsarlo) se ve su inicio.
      if (layout == InterfaceLayout.desktop) {
        final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey(ThemeRegistry.neonPulseId))));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(controller.activeSpec.id, ThemeRegistry.neonPulseId);
        expect(find.text('Pulso de neón'), findsNWidgets(2));
        expect(FluxerThemes.active, isNull);
        await shot('neon');
        await mouse.removePointer();
      }
      await tester.ensureVisible(find.byKey(const ValueKey('fluxer:${FluxerThemes.dynamicId}')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('fluxer:${FluxerThemes.dynamicId}')));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await shot('pregunta');
      await tester.tap(find.text('Dejar como viene'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(asIs, isTrue);
      expect(FluxerThemes.isDynamic, isTrue);

      await show(const FluxerThemesScreen());
      expect(find.text('Quitar el tema Fluxer'), findsOneWidget);
      await shot('ajustes');
      final other = find.byKey(ValueKey('fluxer_theme_${FluxerThemes.selectable.first.id}'));
      await tester.tap(other);
      await tester.pump(const Duration(milliseconds: 300));
      expect(FluxerThemes.isDynamic, isFalse);
      expect(find.descendant(of: other, matching: find.byIcon(Icons.check_circle)), findsOneWidget);
      await show(const FluxerOwnSettingsScreen());
      await tester.scrollUntilVisible(find.text('Fecha de nacimiento'), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Fecha de nacimiento'));
      await shot('fluxerplayer');
      expect(find.text('29 de febrero de 1988'), findsOneWidget);
      await tester.tap(find.text('Fecha de nacimiento'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('+').last);
      await tester.pump();
      expect(find.text('1989'), findsOneWidget);
      await shot('fecha');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }, variant: TargetPlatformVariant.only(platform));
  }
}
