import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/fluxer/screensaver/fluxer_screensaver.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screensaver/screensaver_controller.dart';
import 'package:moonfin/ui/screensaver/screensaver_host.dart';
import 'package:playback_core/playback_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// El salvapantallas en el ordenador (las pruebas corren como en Linux/Windows).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserPreferences prefs;
  late PlaybackManager manager;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    await prefs.set(UserPreferences.screensaverTimeout, ScreensaverTimeout.m5);
    manager = PlaybackManager();
  });

  tearDown(() {
    manager.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  void idle(void Function(FakeAsync async, ScreensaverController c) body) {
    fakeAsync((async) {
      final controller = ScreensaverController(prefs, manager);
      body(async, controller);
      controller.dispose();
    });
  }

  PointerHoverEvent mouse(double x) => PointerHoverEvent(position: Offset(x, 0));

  test('sale al dejar de usar la app, y el ratón cuenta como uso', () {
    idle((async, c) {
      async.elapse(const Duration(minutes: 4));
      c.mouseMoved(mouse(1));
      async.elapse(const Duration(minutes: 4));
      expect(c.visible.value, isFalse);
      async.elapse(const Duration(minutes: 1));
      expect(c.visible.value, isTrue);
      // La pantalla se apaga cuando diga el ordenador.
      expect(c.holdsScreenOn, isFalse);
    });
  });

  test('con otra ventana delante no sale, y si estaba, se quita', () {
    idle((async, c) {
      c.windowFocused = false;
      async.elapse(const Duration(hours: 1));
      expect(c.visible.value, isFalse);
      c.windowFocused = true;
      async.elapse(const Duration(minutes: 5));
      expect(c.visible.value, isTrue);
      c.windowFocused = false;
      expect(c.visible.value, isFalse);
    });
  });

  test('con un vídeo en marcha no sale; apagado, tampoco', () async {
    idle((async, c) {
      c.setPlaybackActive(true);
      async.elapse(const Duration(hours: 1));
      expect(c.visible.value, isFalse);
    });
    await prefs.set(UserPreferences.screensaverEnabled, false);
    idle((async, c) {
      async.elapse(const Duration(hours: 1));
      expect(c.visible.value, isFalse);
    });
  });

  test('un roce del ratón no lo cierra; moverlo, sí', () async {
    final c = ScreensaverController(prefs, manager)..showNow();
    c.mouseMoved(mouse(0));
    c.mouseMoved(mouse(300)); // recién salido: aún no cuenta
    expect(c.visible.value, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 750));
    c.mouseMoved(mouse(305));
    expect(c.visible.value, isTrue);
    c.mouseMoved(mouse(340));
    expect(c.visible.value, isFalse);
    c.dispose();
  });

  test('la rueda y el clic lo cierran, y ese clic no hace nada más', () {
    final c = ScreensaverController(prefs, manager)..showNow();
    c.mouseScrolled();
    expect(c.visible.value, isFalse);
    c.showNow();
    const click = PointerDownEvent(pointer: 7);
    c.dismissWithPointer(click);
    expect(c.visible.value, isFalse);
    expect(c.pointerDismissed(click), isTrue);
    expect(c.pointerDismissed(const PointerDownEvent(pointer: 8)), isFalse);
    c.dispose();
  });

  testWidgets('en pantalla: tapa la app, sin flecha, y al mover el ratón se va', (tester) async {
    await prefs.set(FluxerScreensaver.preference, FluxerScreensaver.digitalClock);
    final c = ScreensaverController(prefs, manager);
    GetIt.instance
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<ScreensaverController>(c);
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerHover: c.mouseMoved,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
            const ScreensaverHost(),
          ],
        ),
      ),
    ));
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: const Offset(100, 100));
    c.showNow();
    await tester.pump();
    await pointer.moveTo(const Offset(102, 100));
    await tester.pump();
    expect(RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1), SystemMouseCursors.none);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 750)));
    await pointer.moveTo(const Offset(200, 100));
    await tester.pump();
    expect(c.visible.value, isFalse);

    // El clic que lo cierra no llega a lo de debajo.
    c.showNow();
    await tester.pump();
    await tester.tapAt(const Offset(300, 300));
    await tester.pump();
    expect(c.visible.value, isFalse);
    expect(taps, 0);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
    await GetIt.instance.reset();
    debugDefaultTargetPlatformOverride = null;
  });
}
