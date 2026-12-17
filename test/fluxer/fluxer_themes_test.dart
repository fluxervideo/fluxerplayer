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
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/fluxer/hub/fluxer_servers.dart';
import 'package:moonfin/fluxer/setup/fluxer_own_settings_screen.dart';
import 'package:moonfin/fluxer/theme/fluxer_page_transition.dart';
import 'package:moonfin/fluxer/theme/fluxer_theme_picker.dart';
import 'package:moonfin/fluxer/theme/fluxer_themes.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/settings/appearance_theme_screen.dart';
import 'package:moonfin/ui/theme/app_theme_controller.dart';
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

void main() {
  late UserPreferences prefs;
  final data = Preference<String>(key: 'fluxer_themes_data', defaultValue: '');

  Future<void> receive(String today) => prefs.set(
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
            }),
            _theme('dos', 'Dos', {'seasonalSurprise': 'christmas'}, selectable: today == 'uno'),
          ],
          'today': {'id': today, 'kind': 'default'},
          'birthday': '1988-02-29',
        }),
      );

  setUpAll(() async {
    if (_shots == null) return;
    for (final (family, path) in [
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
  });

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
      await show(FluxerThemePickerScreen(timeline: const SizedBox(), onDone: (v) => asIs = v, onBack: () {}));
      expect(find.text('Temas Fluxer'), findsOneWidget);
      await shot('elegir');
      await tester.tap(find.text('Dinámico'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await shot('pregunta');
      await tester.tap(find.text('Dejar como viene'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(asIs, isTrue);
      expect(FluxerThemes.isDynamic, isTrue);

      await show(const AppearanceThemeScreen());
      expect(find.text('Quitar el tema Fluxer'), findsOneWidget);
      await shot('ajustes');
      await show(const FluxerOwnSettingsScreen());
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
