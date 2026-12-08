import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screensaver/screensaver_controller.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:playback_core/playback_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final key in [LogicalKeyboardKey.escape, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.select]) {
    testWidgets('${key.keyLabel}: cierra el salvapantallas y no llega a la app', (tester) async {
      PlatformDetection.setTvMode(true);
      SharedPreferences.setMockInitialValues({});
      final store = PreferenceStore();
      await store.init();
      final manager = PlaybackManager();
      final controller = ScreensaverController(UserPreferences(store), manager);
      HardwareKeyboard.instance.addHandler(controller.handleKeyEvent);
      FocusManager.instance.addEarlyKeyEventHandler(controller.fluxerEarlyKeyEvent);

      final seen = <KeyEvent>[];
      await tester.pumpWidget(Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          seen.add(event);
          return KeyEventResult.handled;
        },
        child: const SizedBox(),
      ));
      await tester.pump();

      controller.showNow();
      await tester.sendKeyDownEvent(key);
      expect(controller.visible.value, isFalse);
      await tester.sendKeyRepeatEvent(key);
      await tester.sendKeyUpEvent(key);
      expect(seen, isEmpty);

      // La siguiente pulsación ya es para la app.
      await tester.sendKeyEvent(key);
      expect(seen, hasLength(2));

      HardwareKeyboard.instance.removeHandler(controller.handleKeyEvent);
      FocusManager.instance.removeEarlyKeyEventHandler(controller.fluxerEarlyKeyEvent);
      controller.dispose();
      manager.dispose();
      PlatformDetection.setTvMode(false);
    });
  }
}
