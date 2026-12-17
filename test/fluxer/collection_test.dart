import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/fluxer/gaming/fluxer_avatars_screen.dart';
import 'package:moonfin/fluxer/gaming/fluxer_collection_screen.dart';
import 'package:moonfin/fluxer/gaming/fluxer_rewards.dart';
import 'package:moonfin/fluxer/screensaver/fluxer_screensaver.dart';
import 'package:moonfin/fluxer/screensaver/fluxer_screensaver_videos.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Con FLUXER_SHOTS=carpeta guarda capturas.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/collection_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Map<String, dynamic> _data({bool savers = true}) => {
  'equipped': {'avatar_id': 2},
  'packs': [
    for (var p = 0; p < 8; p++)
      {
        'name': 'Pack $p',
        'avatars': [for (var i = 0; i < 12; i++) {'id': p * 12 + i, 'name': 'Avatar ${p * 12 + i}', 'owned': true}],
      },
  ],
  'collection': [
    {
      'type': 'avatar', 'name': 'Avatares', 'shape': 'circle',
      'items': [for (var i = 0; i < 57; i++) {'id': i, 'name': 'Avatar $i', 'detail': 'Pack', 'new': i == 0}],
    },
    if (savers)
      {
        'type': 'screensaver', 'name': 'Salvapantallas', 'shape': 'wide',
        'items': [
          {'id': 6, 'name': 'Hoguera con gato', 'detail': 'Logro «Gatuno»', 'youtube_id': 'WfrB7rENiI4', 'earned_at': '2026-12-17T01:00:00Z'},
          {'id': 5, 'name': 'Hoguera navideña', 'detail': 'Logro «Noctámbulo»', 'youtube_id': '4bLZnflPC14'},
        ],
      },
    if (savers)
      {
        'type': 'sound', 'name': 'Sonidos', 'shape': 'circle',
        'items': [{'id': 1, 'name': 'Campana'}],
      },
  ],
};

void main() {
  late UserPreferences prefs;

  setUpAll(() async {
    if (_shots == null) return;
    for (final (family, path) in [
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? '/home/devilgaia/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(prefs);
    FluxerRewards.fetch = () async => _data();
  });
  tearDown(() async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    await GetIt.instance.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> open(WidgetTester tester, InterfaceLayout layout, Size size) async {
    PlatformDetection.setInterfaceLayout(layout);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const FluxerCollectionScreen(),
      ),
    ));
    await settle(tester);
  }

  for (final (layout, size, platform) in [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.desktop, const Size(1600, 900), TargetPlatform.linux),
    (InterfaceLayout.phone, const Size(390, 844), TargetPlatform.android),
  ]) {
    testWidgets('los grupos, el filtro, poner el salvapantallas y abrir un avatar (${layout.name})', (tester) async {
      await open(tester, layout, size);
      await _shot(tester, '${layout.name}_all');
      await tester.tap(find.text('Salvapantallas').first);
      await settle(tester);
      expect(find.text('Hoguera con gato'), findsOneWidget);
      expect(find.byKey(const ValueKey('avatar-0')), findsNothing);
      await _shot(tester, '${layout.name}_savers');

      await tester.tap(find.text('Hoguera con gato'));
      await settle(tester);
      await _shot(tester, '${layout.name}_dialog');
      await tester.tap(find.text('Usar como salvapantallas'));
      await settle(tester);
      expect(prefs.get(UserPreferences.screensaverEnabled), isTrue);
      expect(FluxerScreensaver.chosen(prefs.get), FluxerScreensaver.videos);
      expect(prefs.get(FluxerScreensaverVideos.videoPreference), 'WfrB7rENiI4');
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      await tester.tap(find.text('Avatares').first);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('avatar-44')));
      await settle(tester);
      expect(find.byType(FluxerAvatarsScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('avatar-44')).hitTestable(), layout == InterfaceLayout.phone ? anything : findsOneWidget);
      expect(find.text('Usar como avatar'), findsOneWidget);
      await _shot(tester, '${layout.name}_avatar');
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('sin salvapantallas no hay grupo ni filtros', (tester) async {
    FluxerRewards.fetch = () async => _data(savers: false);
    await open(tester, InterfaceLayout.desktop, const Size(1280, 720));
    expect(find.text('Salvapantallas'), findsNothing);
    expect(find.text('Todo'), findsNothing);
    expect(find.text('Avatares'), findsOneWidget);
  });

  testWidgets('con el mando se baja por la lista', (tester) async {
    await open(tester, InterfaceLayout.tv, const Size(960, 540));
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(find.text('Cerrar'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
