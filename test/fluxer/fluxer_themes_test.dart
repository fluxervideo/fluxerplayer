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
import 'package:moonfin/fluxer/setup/fluxer_setup_screen.dart';
import 'package:moonfin/ui/navigation/destinations.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin/fluxer/player/fluxer_logo_light.dart';
import 'package:moonfin/fluxer/player/fluxer_season_logo.dart';
import 'package:moonfin/fluxer/theme/fluxer_page_transition.dart';
import 'package:moonfin/fluxer/fluxer_strings.dart';
import 'package:moonfin/fluxer/theme/fluxer_theme_catalog.dart';
import 'package:moonfin/fluxer/theme/fluxer_theme_picker.dart';
import 'package:moonfin/fluxer/sound/fluxer_sounds.dart';
import 'package:moonfin/fluxer/theme/fluxer_themes.dart';
import 'package:moonfin/fluxer/theme/fluxer_themes_section.dart';
import 'package:moonfin/fluxer/widgets/fluxer_date_dialog.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/setup/setup_wizard_previews.dart';
import 'package:moonfin/ui/theme/app_theme_controller.dart';
import 'package:moonfin/ui/widgets/playback/player_loading_overlay.dart';
import 'package:moonfin/ui/widgets/settings/settings_panel.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserPreferences prefs;

  final uno = _theme('uno', 'Uno', {
    'seasonalSurprise': 'sakura',
    'seasonalDensity': 'heavy',
    'browsingBlur': '15',
    'pageTransition': 'slide',
    'navbarOpacity': 33,
    'opcionNueva': 'x',
    'menuSound': 'aun_no_existe',
  });
  Map<String, dynamic> dos({bool selectable = false}) => _theme(
      'dos',
      'Dos',
      {
        'seasonalSurprise': 'christmas',
        'loadingLogo': 'christmas',
        'menuSound': 'christmas',
        'loadingAnimationSize': 'large',
        'decorationLeft': 'https://hub.example/a.webp',
      },
      selectable: selectable);

  Future<void> receive(String today, {String? birthday = '1988-02-29', String season = '', Object? mine}) => FluxerThemes.receive({
        'format': 2,
        'themes': [uno, dos(selectable: today == 'uno')],
        'today': {'id': today, 'kind': season.isEmpty ? 'default' : 'range', 'season': season},
        'birthday': birthday,
        'mine': mine,
      });

  T read<T>(Preference<T> pref) => prefs.get(pref);

  Widget app(AppThemeController controller, Widget home) => RepaintBoundary(
        key: _boundary,
        child: AppThemeScope(
          controller: controller,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
            locale: const Locale('es'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: home,
          ),
        ),
      );

  // La letra de verdad: con la de las pruebas, cada una es un cuadrado.
  setUpAll(() async {
    for (final (family, path) in [
      ('Montserrat', 'assets/fonts/Montserrat-Medium.ttf'),
      ('Montserrat', 'assets/fonts/Montserrat-ExtraBold.ttf'),
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('NotoSans', 'assets/fonts/NotoSans-Regular.ttf'),
      if (_shots != null) ('MaterialIcons', '/home/devilgaia/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
    }
  });

  setUp(() async {
    // Donde se guardan las imágenes del tema.
    final folder = Directory.systemTemp.createTempSync('temas');
    addTearDown(() => folder.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => folder.path);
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
    await prefs.set(Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0), 13);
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
      await prefs.set(Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0), 13);
    await prefs.set(Preference<bool>(key: 'fluxer_setup_home_pending', defaultValue: false), true);
      await receive('dos', birthday: null);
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
      // Primero espera a las filas del Inicio, que aquí no llegan.
      expect(find.text('¿Cuándo es tu cumpleaños?'), findsNothing);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('¿Cuándo es tu cumpleaños?'), findsOneWidget);
      await _shot(tester, 'cumple_${layout.name}');
      final year = find.byKey(const ValueKey('year'));
      final month = find.byKey(const ValueKey('month'));
      await tester.drag(year, const Offset(0, -120));
      await tester.drag(month, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.widget<FluxerDatePicker>(find.byType(FluxerDatePicker)).value.year, greaterThan(1990));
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
      await prefs.set(version, 13);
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
      expect(find.text('Así es tu Inicio'), findsNothing);
      if (arrive) {
        FluxerHomeArrange.debugData = {
          'rows': [
            {'key': 'resume', 'kind': 'moonfin', 'moonfin_type': 'resume', 'name': 'Seguir viendo', 'style': <String, dynamic>{}, 'locks': <String, dynamic>{}},
          ],
          'catalog': const [],
          'all_style': const {'type': 'carousel'},
        };
        await wait(5);
        expect(find.text('Así es tu Inicio'), findsOneWidget);
        await tester.tap(find.text('Dejarlo así'));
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
    expect(find.text('Dejarlo como lo tengo'), findsOneWidget);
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

  testWidgets('el tema va por encima de los ajustes, y cada uno guarda sus cambios', (tester) async {
    await prefs.set(UserPreferences.seasonalSurprise, 'snow');
    FluxerThemes.restore();
    final controller = AppThemeController.fromPreferences(prefs);
    addTearDown(controller.dispose);
    prefs.addListener(() => controller.refreshFromPreferences(prefs));
    await receive('dos');
    // Sin haber elegido, el dinámico.
    expect(FluxerThemes.isDynamic, isTrue);
    expect(read(UserPreferences.seasonalSurprise), 'christmas');

    await FluxerThemes.choose('uno');
    await tester.pump();
    expect(controller.pickedThemeId, 'uno');
    expect(read(UserPreferences.seasonalSurprise), 'sakura');
    expect(read(UserPreferences.browsingBackgroundBlurAmount), 15);
    expect(read(UserPreferences.navbarOpacity), 33);
    expect(read(FluxerPageTransition.preference), FluxerPageTransition.slide);
    expect(FluxerThemes.own(() => read(UserPreferences.seasonalSurprise)), 'snow');

    // Lo cambiado es de ese tema: en otro no está, y al volver, sí.
    await prefs.set(UserPreferences.seasonalSurprise, 'leaves');
    expect(read(UserPreferences.seasonalSurprise), 'leaves');
    expect(FluxerThemes.own(() => read(UserPreferences.seasonalSurprise)), 'snow');
    await FluxerThemes.choose(FluxerThemes.dynamicId);
    expect(read(UserPreferences.seasonalSurprise), 'christmas');
    await FluxerThemes.choose('uno');
    expect(read(UserPreferences.seasonalSurprise), 'leaves');
    // Dejarlo como viene no cuenta como cambio.
    await FluxerThemes.setOption('seasonalSurprise', 'sakura');
    expect(FluxerThemes.hasChanges, isFalse);

    // Una combinación de colores no quita el tema.
    await controller.applyThemeById(prefs, ThemeRegistry.glassId);
    await tester.pump();
    expect(FluxerThemes.active?.id, 'uno');
    expect(FluxerThemes.look!.spec.colors.accent, ThemeRegistry.availableThemes[ThemeRegistry.glassId]!.colors.accent);
    expect(read(UserPreferences.seasonalSurprise), 'sakura');
    await FluxerThemes.reset();
    await tester.pump();
    expect(controller.pickedThemeId, 'uno');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('con el dinámico, lo de una época no pasa a la siguiente; lo bloqueado, sí', (tester) async {
    FluxerThemes.restore();
    await receive('dos', season: '2026-12-01');
    await FluxerThemes.setOption('seasonalSurprise', 'confetti');
    await FluxerThemes.lock({'menuSound': 'none'}, allThemes: true, here: false);
    expect(FluxerThemes.menuSound, FluxerMenuSound.none);
    await receive('uno');
    expect(FluxerThemes.active?.id, 'uno');
    expect(read(UserPreferences.seasonalSurprise), 'sakura');
    expect(FluxerThemes.menuSound, FluxerMenuSound.none);
    // Al año siguiente vuelve limpio.
    await receive('dos', season: '2027-12-01');
    expect(read(UserPreferences.seasonalSurprise), 'christmas');
    // Cambiar algo bloqueado lo deja bloqueado con lo nuevo.
    await FluxerThemes.setOption('menuSound', 'normal');
    expect(FluxerThemes.locks.single.value, 'normal');
    // Restablecer no quita los bloqueos.
    await FluxerThemes.setOption('seasonalSurprise', 'snow');
    await FluxerThemes.reset();
    expect(read(UserPreferences.seasonalSurprise), 'christmas');
    expect(FluxerThemes.menuSound, FluxerMenuSound.normal);
    await FluxerThemes.unlock(FluxerThemes.locks.single);
    expect(FluxerThemes.menuSound, FluxerMenuSound.christmas);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('manda antes el bloqueo de este aparato, y después el de solo este tema', (tester) async {
    FluxerThemes.restore();
    await receive('uno', mine: {
      'choice': 'uno',
      'changes': <dynamic>[],
      'locks': [
        {'key': 'seasonalSurprise', 'value': 'snow', 'theme': '', 'here': false},
        {'key': 'seasonalSurprise', 'value': 'leaves', 'theme': 'uno', 'here': false},
        {'key': 'navbarOpacity', 'value': 20, 'theme': 'uno', 'here': false},
        {'key': 'navbarOpacity', 'value': 80, 'theme': '', 'here': true},
      ],
    });
    expect(read(UserPreferences.seasonalSurprise), 'leaves');
    expect(read(UserPreferences.navbarOpacity), 80);
    await FluxerThemes.choose('dos');
    expect(read(UserPreferences.seasonalSurprise), 'snow');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('probar un tema o una opción no guarda nada', (tester) async {
    FluxerThemes.restore();
    await receive('dos');
    await FluxerThemes.choose('uno');
    FluxerThemes.tryOut(choice: FluxerThemes.dynamicId);
    expect(read(UserPreferences.seasonalSurprise), 'christmas');
    expect(FluxerThemes.active?.id, 'uno');
    FluxerThemes.tryOut(changes: {'accent': '#FFFF2E92'});
    expect(read(UserPreferences.seasonalSurprise), 'sakura');
    expect(FluxerThemes.shown!.spec.colors.accent, const Color(0xFFFF2E92));
    FluxerThemes.endTry();
    expect(FluxerThemes.shown!.spec.colors.accent, FluxerThemes.active!.spec.colors.accent);
    expect(FluxerThemes.hasChanges, isFalse);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('quien viene de los temas de antes sigue con el suyo y lo que cambió', (tester) async {
    await prefs.set(Preference<String>(key: 'fluxer_theme', defaultValue: ''), 'uno');
    await prefs.set(Preference<String>(key: 'fluxer_theme_changes', defaultValue: ''), jsonEncode({'theme': 'uno', 'values': {UserPreferences.seasonalSurprise.key: 'leaves'}}));
    // Lo que la app tenía guardado, sin decir el formato.
    await prefs.set(Preference<String>(key: 'fluxer_themes_data', defaultValue: ''), jsonEncode({'themes': [uno], 'today': {'id': 'uno', 'kind': 'default'}}));
    FluxerThemes.restore();
    expect(read(UserPreferences.seasonalSurprise), 'leaves');
    await receive('dos');
    expect(FluxerThemes.choice, 'uno');
    expect(read(UserPreferences.seasonalSurprise), 'leaves');
    expect(FluxerThemes.isChanged('seasonalSurprise'), isTrue);
    await tester.pump(const Duration(seconds: 2));
  });

  test('el sonido de los menús es el del tema; si no lo conoce o se quita, el normal', () async {
    FluxerThemes.restore();
    await receive('dos');
    expect(FluxerThemes.menuSound, FluxerMenuSound.christmas);
    await FluxerThemes.choose('');
    expect(FluxerThemes.menuSound, FluxerMenuSound.normal);
    await FluxerThemes.choose(FluxerThemes.dynamicId);
    await receive('uno');
    expect(FluxerThemes.menuSound, FluxerMenuSound.normal);
  });

  testWidgets('al cargar, el logo con la luz', (tester) async {
    FluxerThemes.restore();
    await receive('dos');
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

  test('cada opción de Personalizar sabe qué hay puesto, y elegirla lo deja puesto', () async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.desktop);
    FluxerThemes.restore();
    await receive('dos');
    final n = (s: FluxerStrings.forLanguage('es'), l10n: await AppLocalizations.delegate.load(const Locale('es')));
    expect(FluxerThemeCatalog.basics.length, lessThanOrEqualTo(6));
    expect({for (final o in FluxerThemeCatalog.all) o.id}.length, FluxerThemeCatalog.all.length);
    for (final option in FluxerThemeCatalog.all) {
      for (final value in option.values(n)) {
        await option.choose(value);
        expect(option.valueIn(FluxerThemes.look!, n)?.changes, value.changes, reason: '${option.id}: ${value.label}');
      }
      await FluxerThemes.setOptions(option.undoChanges);
      expect(option.isChanged, isFalse, reason: option.id);
    }
  });

  for (final (layout, size, platform) in [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.desktop, const Size(1280, 720), TargetPlatform.linux),
    (InterfaceLayout.phone, const Size(390, 844), TargetPlatform.android),
  ]) {
    group(layout.name, () {
      final phone = layout == InterfaceLayout.phone;
      final only = TargetPlatformVariant.only(platform);
      late AppThemeController controller;

      Future<void> start(WidgetTester tester) async {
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
        await receive('dos');
        controller = AppThemeController.fromPreferences(prefs);
        addTearDown(controller.dispose);
        void refresh() => controller.refreshFromPreferences(prefs);
        prefs.addListener(refresh);
        addTearDown(() => prefs.removeListener(refresh));
      }

      Future<void> wait(WidgetTester tester) async {
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      Future<void> tap(WidgetTester tester, Finder what) async {
        await tester.ensureVisible(what.last);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(what.last);
        await wait(tester);
      }

      Future<void> back(WidgetTester tester) async {
        expect(SettingsPanel.backHandlers.last(), isTrue);
        await tester.pump();
      }

      Future<void> end(WidgetTester tester) async {
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      }

      testWidgets('elegir tema en el asistente, y personalizarlo', (tester) async {
        await start(tester);
        var done = 0;
        var left = 0;
        await tester.pumpWidget(app(controller, FluxerThemePickerScreen(timeline: const SizedBox(), onDone: () => done++, onBack: () => left++)));
        await wait(tester);
        expect(find.text('Usar «Dinámico»'), findsOneWidget);
        await _shot(tester, 'temas_${layout.name}_elegir');
        if (phone) {
          await tap(tester, find.byType(DropdownButton<String>));
          await tap(tester, find.text('Uno'));
        } else {
          await tap(tester, find.byKey(const ValueKey('uno')));
          expect(FocusManager.instance.primaryFocus?.debugLabel, 'fluxer_theme_use');
        }
        // Se ve, pero aún no está puesto.
        expect(FluxerThemes.shown?.theme.id, 'uno');
        expect(FluxerThemes.active?.id, 'dos');
        expect(done, 0);
        await tap(tester, find.text('Personalizar'));
        expect(FluxerThemes.active?.id, 'uno');
        expect(find.text('Efecto en pantalla'), findsOneWidget);
        expect(find.text('Más opciones'), findsOneWidget);
        await _shot(tester, 'temas_${layout.name}_personalizar');
        await tap(tester, find.text('Efecto en pantalla'));
        await _shot(tester, 'temas_${layout.name}_efecto');
        await tap(tester, find.text('Nieve'));
        expect(read(UserPreferences.seasonalSurprise), 'snow');
        if (phone) await tester.binding.handlePopRoute();
        await wait(tester);
        expect(find.text('Más opciones'), findsOneWidget);
        // Atrás: a elegir tema, y otra vez, al paso anterior.
        await tester.binding.handlePopRoute();
        await wait(tester);
        expect(find.text('Usar «Uno»'), findsOneWidget);
        expect(left, 0);
        await tap(tester, find.text('Usar «Uno»'));
        expect(done, 1);
        await end(tester);
      }, variant: only);

      testWidgets('Personalizar en Ajustes: más opciones, bloquear, lo bloqueado y restablecer', (tester) async {
        await start(tester);
        await tester.pumpWidget(app(controller, const FluxerThemeCustomizeScreen()));
        await wait(tester);
        expect(find.text('Restablecer el tema'), findsNothing);
        await _shot(tester, 'ajustes_${layout.name}_personalizar');
        await tap(tester, find.text('Más opciones'));
        await _shot(tester, 'ajustes_${layout.name}_mas');
        await tap(tester, find.text('Forma y letra'));
        await tap(tester, find.text('Esquinas'));
        await tap(tester, find.text('Rectas'));
        expect(FluxerThemes.isChanged('radius'), isTrue);
        for (var i = 0; i < (phone ? 3 : 2); i++) {
          await back(tester);
          await wait(tester);
        }
        expect(find.text('Más opciones'), findsOneWidget);

        // Bloquear el efecto, que es de esta época, en todos los temas.
        await tap(tester, find.byKey(const ValueKey('lock_seasonalSurprise')));
        expect(find.textContaining('todo el año'), findsNothing);
        await tap(tester, find.text('En todos los temas'));
        await _shot(tester, 'ajustes_${layout.name}_bloquear');
        expect(find.textContaining('todo el año'), findsOneWidget);
        await tap(tester, find.text('Bloquear'));
        expect(FluxerThemes.locks.single, (key: 'seasonalSurprise', value: 'christmas', theme: '', here: false));
        await tap(tester, find.text('Lo bloqueado (1)'));
        await _shot(tester, 'ajustes_${layout.name}_bloqueado');
        await tap(tester, find.byIcon(Icons.lock_open_rounded));
        expect(FluxerThemes.locks, isEmpty);
        await back(tester);
        await wait(tester);

        await tap(tester, find.text('Restablecer el tema'));
        await tap(tester, find.text('Restablecer el tema'));
        expect(FluxerThemes.hasChanges, isFalse);
        expect(find.text('Más opciones'), findsOneWidget);
        await end(tester);
      }, variant: only);

      testWidgets('Ajustes › Tema y la lista de temas', (tester) async {
        await start(tester);
        await tester.pumpWidget(app(controller, const FluxerThemeSettingsScreen()));
        await wait(tester);
        await _shot(tester, 'ajustes_${layout.name}_tema');
        expect(find.text('Dinámico · Dos'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('29 de febrero de 1988'), 200, scrollable: find.byType(Scrollable).first);
        await tester.pumpWidget(app(controller, const FluxerThemesScreen()));
        await wait(tester);
        final other = find.byKey(const ValueKey('fluxer_theme_uno'));
        await tap(tester, other);
        expect(FluxerThemes.choice, 'uno');
        expect(find.descendant(of: other, matching: find.byIcon(Icons.check_circle)), findsOneWidget);
        await _shot(tester, 'ajustes_${layout.name}_temas');
        await end(tester);
      }, variant: only);
    });
  }
}
