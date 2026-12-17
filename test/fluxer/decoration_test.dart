import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/data/models/media_bar_slide_item.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/fluxer/hub/fluxer_servers.dart';
import 'package:moonfin/fluxer/hub/fluxer_settings_pane.dart';
import 'package:moonfin/fluxer/hub/fluxer_subscription_card.dart';
import 'package:moonfin/fluxer/media_bar/fluxer_media_bar_view.dart';
import 'package:moonfin/fluxer/theme/fluxer_decoration.dart';
import 'package:moonfin/fluxer/theme/fluxer_themes.dart';
import 'package:moonfin/fluxer/theme/fluxer_themes_section.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/settings/settings_side_panel.dart';
import 'package:moonfin/ui/theme/app_theme_controller.dart';
import 'package:moonfin/ui/widgets/media_card.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Con FLUXER_SHOTS=<carpeta> guarda las pantallas como imagen, con las piezas
/// de FLUXER_DECO=<carpeta>.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _art = Platform.environment['FLUXER_DECO'];
final _boundary = GlobalKey();
final _pixel = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class _Session extends Fake implements SessionRepository {
  @override
  String? activeServerId = 's';
  @override
  String? activeUserId = 'u';
  @override
  Stream<SessionState> get stateStream => const Stream.empty();
}

void main() {
  late UserPreferences prefs;
  final data = Preference<String>(key: 'fluxer_themes_data', defaultValue: '');

  Future<void> receive(Map<String, Object> options) async {
    final real = Platform.environment['FLUXER_THEMES'];
    final spec = real == null
        ? ThemeRegistry.availableThemes['fluxer']!.toStoredJson()
        : ((jsonDecode(File(real).readAsStringSync()) as Map)['themes'] as List).last['spec'] as Map<String, dynamic>;
    await prefs.set(
      data,
      jsonEncode({
        'themes': [
          {
            'id': 'navi',
            'name': 'Navi',
            'selectable': true,
            'spec': {...spec, 'id': 'navi', 'displayName': 'Navi'}..remove('layout'),
            'options': {'global': options},
          },
        ],
        'today': {'id': 'navi', 'kind': 'range'},
      }),
    );
    await FluxerThemes.choose('navi');
  }

  String url(String name) => 'https://hub.example/$name.webp';
  final all = <String, Object>{
    'decorationLeft': url('left'),
    'decorationRight': url('right'),
    'decorationTop': url('top'),
    'decorationBackground': url('bg'),
    'decorationPanel': url('panel'),
    'decorationCards': url('cards'),
  };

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
    FlutterSecureStorage.setMockInitialValues({});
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
    FluxerHubClient.instance.forgetCachedTokens();
    await FluxerHubClient.instance.saveToken('t', serverId: 's', userId: 'u');
    FluxerHubClient.instance.debugMe('t', {
      'plan': {'status': 'active', 'name': 'Gratis indefinido', 'auto_renew': true},
      'customer': {'email': 'cliente@example.com', 'balance': 0, 'groups': ['Miembro inaugural']},
    });
    FluxerDecoration.debugImage = (url) => _art == null
        ? MemoryImage(_pixel)
        : MemoryImage(File('$_art/${Uri.parse(url).pathSegments.last}').readAsBytesSync());
    FluxerThemes.restore();
  });
  tearDown(() async {
    FluxerDecoration.debugImage = null;
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    await FluxerThemes.choose('');
    await FluxerHubClient.instance.clearToken();
    await GetIt.instance.reset();
    FluxerThemes.resetForTest();
  });

  final images = find.byWidgetPredicate((w) => w is Image && (w.image is MemoryImage));

  testWidgets('el usuario puede quitarla, y el menú izquierdo quita esa esquina', (tester) async {
    await receive(all);
    final atTop = ValueNotifier(true);
    addTearDown(atTop.dispose);
    NavigationLayout.positionNotifier.value = NavbarPosition.top;
    Future<void> show(Widget child) async {
      await tester.pumpWidget(MaterialApp(home: child));
      await tester.pump(const Duration(milliseconds: 400));
    }

    await show(FluxerDecorationLayer.home(atTop: atTop));
    expect(images, findsNWidgets(3));
    atTop.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 0);

    await tester.pumpWidget(const SizedBox());
    NavigationLayout.positionNotifier.value = NavbarPosition.left;
    await show(FluxerDecorationLayer.home(atTop: atTop));
    expect(images, findsNWidgets(2));
    await show(const FluxerDecorationLayer.settings());
    expect(images, findsNWidgets(4));

    await tester.pumpWidget(const MaterialApp(
      locale: Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: FluxerThemesScreen(),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('fluxer_theme_decoration')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(FluxerDecoration.active, isNull);
    await show(const FluxerDecorationLayer.settings());
    expect(images, findsNothing);

    await prefs.set(FluxerDecoration.enabledPreference, true);
    await receive({...all, 'decorationSettings': false, 'decorationLeft': 'http://no'});
    expect(FluxerDecoration.inSettings, isNull);
    expect(FluxerDecoration.active!.left, isNull);
    await receive({'decorationSize': 'large'});
    expect(FluxerDecoration.active, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  test('cada título, siempre la misma pieza, y distinta de la de al lado', () {
    for (final count in [2, 5, 12]) {
      for (var i = 0; i < 300; i++) {
        final piece = FluxerCardPieces.pick(FluxerCardPieces.seed('id$i', i), count);
        expect(piece, inInclusiveRange(0, count - 1));
        expect(piece, isNot(FluxerCardPieces.pick(FluxerCardPieces.seed('id${i * 7}', i + 1), count)));
        expect(piece, FluxerCardPieces.pick(FluxerCardPieces.seed('id$i', i + 2), count));
      }
    }
    expect(FluxerCardPieces.pick(9, 1), 0);
  });

  testWidgets('las carátulas del inicio', (tester) async {
    tester.view.physicalSize = const Size(1280, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await receive(all);
    final items = [
      for (final (i, title) in ['Órbita', 'Nébula', 'El último tren', 'Aura', 'Sombra roja', 'Horizonte', 'Gala', 'Ruta 9'].indexed)
        MediaBarSlideItem(itemId: 'm$i', serverId: 's', title: title, year: 2020 + i, itemType: 'Movie'),
    ];
    await tester.pumpWidget(RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          backgroundColor: const Color(0xFF5A1426),
          body: Column(children: [
            SizedBox(height: 440, child: FluxerMediaBarView(items: items, index: 1)),
            const SizedBox(height: 40),
            Row(spacing: 18, children: [
              for (var i = 0; i < 7; i++)
                MediaCard(
                  title: items[i].title,
                  art: ColoredBox(color: Colors.primaries[i * 2]),
                  width: i == 6 ? 320 : 140,
                  aspectRatio: i == 6 ? 320 / 210 : 2 / 3,
                  isPlayed: i == 1,
                  unplayedCount: i == 3 ? 4 : null,
                  itemType: 'Series',
                  fluxerPiece: FluxerCardPieces.seed(items[i].itemId, i),
                ),
            ]),
          ]),
        ),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    if (_shots != null) {
      await tester.runAsync(() async {
        final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_shots/deco_caratulas.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  for (final (layout, size, platform) in [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.desktop, const Size(1280, 720), TargetPlatform.linux),
    (InterfaceLayout.desktop, const Size(2560, 1080), TargetPlatform.linux),
    (InterfaceLayout.phone, const Size(390, 844), TargetPlatform.android),
  ]) {
    testWidgets('en Ajustes (${layout.name} ${size.width.round()})', (tester) async {
      PlatformDetection.setInterfaceLayout(layout);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await receive(all);
      final controller = AppThemeController.fromPreferences(prefs);
      addTearDown(controller.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        // Sin cerrarlo: cerraría también los ajustes.
        container: ProviderContainer(),
        child: RepaintBoundary(
          key: _boundary,
          child: AppThemeScope(
            controller: controller,
            child: MaterialApp(
              theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto', scaffoldBackgroundColor: AppColorScheme.background),
              locale: const Locale('es'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SettingsSidePanel(),
            ),
          ),
        ),
      ));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(FluxerSubscriptionCard), findsOneWidget);
      if (layout != InterfaceLayout.phone) expect(find.byType(FluxerSettingsPane), findsOneWidget);
      expect(images, findsNWidgets(5));
      if (_shots != null) {
        await tester.runAsync(() async {
          for (final element in images.evaluate().toList()) {
            await precacheImage((element.widget as Image).image, element);
          }
        });
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(() async {
          final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_shots/deco_${layout.name}_${size.width.round()}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }, variant: TargetPlatformVariant.only(platform));
  }
}
