import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../../fluxer/screensaver/fluxer_screensaver.dart'; // FLUXER:
import '../../preference/user_preferences.dart'; // FLUXER:
import 'screensaver_controller.dart';
import 'screensaver_view.dart';

class ScreensaverHost extends StatelessWidget {
  const ScreensaverHost({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = GetIt.instance<ScreensaverController>();
    return ValueListenableBuilder<bool>(
      valueListenable: controller.visible,
      builder: (context, visible, _) {
        if (!visible) {
          return const SizedBox.shrink();
        }
        // FLUXER: el salvapantallas elegido.
        final prefs = GetIt.instance<UserPreferences>();
        final fluxer = FluxerScreensaver.current(prefs.get);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: controller.dismissWithPointer, // FLUXER:
          child: MouseRegion( // FLUXER: sin la flecha del ratón
            cursor: SystemMouseCursors.none,
            child: fluxer ?? const ScreensaverView(),
          ),
        );
      },
    );
  }
}
