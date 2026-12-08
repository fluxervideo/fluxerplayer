import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/fluxer/screensaver/fluxer_digital_clock.dart';
import 'package:moonfin/fluxer/screensaver/fluxer_screensaver.dart';
import 'package:moonfin/fluxer/screensaver/fluxer_screensaver_videos.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screensaver/screensaver_controller.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:playback_core/playback_core.dart';
import 'package:moonfin/ui/screens/settings/screensaver_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a más atenuación, más oscuro, sin llegar a negro', () {
    final lums = [0, 30, 60, 90].map((d) => FluxerDigitalClock.colorFor(d).computeLuminance()).toList();
    for (var i = 1; i < lums.length; i++) {
      expect(lums[i], lessThan(lums[i - 1]));
    }
    expect(lums.last, greaterThan(0));
  });

  for (final use24 in [true, false]) {
    testWidgets('se dibuja y se mueve (24 h: $use24)', (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: FluxerDigitalClock(dimming: 30, use24Hour: use24)));
      await tester.pump(const Duration(milliseconds: 100));
      final colon = find.text(':').first;
      expect(find.text(':'), findsNWidgets(2));
      final before = tester.getTopLeft(colon);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(tester.getTopLeft(colon), isNot(before));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('cada salvapantallas enseña solo sus ajustes', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await GetIt.instance.reset();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    GetIt.instance.registerSingleton<PreferenceStore>(store);
    GetIt.instance.registerSingleton<UserPreferences>(prefs);
    addTearDown(GetIt.instance.reset);
    await prefs.set(FluxerScreensaver.preference, FluxerScreensaver.digitalClock);
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ScreensaverSettingsScreen(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Digital clock'), findsOneWidget);
    expect(find.text('Timeout'), findsOneWidget);
    expect(find.text('Dimming Level'), findsOneWidget);
    expect(find.text('Visual Components'), findsNothing);
    expect(find.text('Library Content'), findsNothing);

    await prefs.set(FluxerScreensaver.preference, FluxerScreensaver.videos);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ScreensaverSettingsScreen(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Hoguera'), findsOneWidget);
    expect(find.text('Hoguera 1'), findsOneWidget);
    expect(find.text('Visual Components'), findsNothing);

    // Lo que mande el Hub, sin actualizar la app.
    Future<void> fromHub(List categories) async {
      await prefs.set(Preference<String>(key: 'fluxer_screensaver_videos', defaultValue: ''), jsonEncode(categories));
      await tester.pumpAndSettle();
    }

    await fromHub([
      {'id': 7, 'name': 'Lluvia', 'videos': [{'id': 1, 'name': 'Bosque', 'youtube_id': 'aaaaaaaaaaa'}]},
      {'id': 8, 'name': 'Universo', 'videos': [{'id': 2, 'name': 'Galaxias', 'youtube_id': 'bbbbbbbbbbb'}]},
      {'id': 9, 'name': 'Vacía', 'videos': []},
    ]);
    expect(find.text('Bosque'), findsOneWidget);
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    expect(find.text('Vacía'), findsNothing);
    await tester.tap(find.text('Universo'));
    await tester.pumpAndSettle();
    expect(find.text('Galaxias'), findsOneWidget);
    expect(FluxerScreensaverVideos.video(prefs.get(FluxerScreensaverVideos.categoryPreference), '')?.youtubeId, 'bbbbbbbbbbb');

    // Quitada del Hub la elegida, la primera; sin ninguna, el de Moonfin.
    await fromHub([
      {'id': 7, 'name': 'Lluvia', 'videos': [{'id': 1, 'name': 'Bosque', 'youtube_id': 'aaaaaaaaaaa'}]},
    ]);
    expect(find.text('Bosque'), findsOneWidget);
    await fromHub([]);
    expect(FluxerScreensaver.chosen(prefs.get), FluxerScreensaver.moonfin);
  });

  testWidgets('«Probar salvapantallas» lo abre al pulsar OK y otra tecla lo cierra', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      const BasicMessageChannel('dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle', StandardMessageCodec()),
      (_) async => <Object?>[null],
    );
    PlatformDetection.setTvMode(true);
    addTearDown(() => PlatformDetection.setTvMode(false));
    await GetIt.instance.reset();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    final controller = ScreensaverController(prefs, PlaybackManager());
    GetIt.instance.registerSingleton<PreferenceStore>(store);
    GetIt.instance.registerSingleton<UserPreferences>(prefs);
    GetIt.instance.registerSingleton<ScreensaverController>(controller);
    addTearDown(GetIt.instance.reset);
    HardwareKeyboard.instance.addHandler(controller.handleKeyEvent);
    addTearDown(() => HardwareKeyboard.instance.removeHandler(controller.handleKeyEvent));
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ScreensaverSettingsScreen(),
    ));
    await tester.pump(const Duration(seconds: 1));
    Focus.of(tester.element(find.text('Try screensaver'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(controller.visible.value, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(controller.visible.value, isFalse);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump(const Duration(seconds: 1));
  });
}
