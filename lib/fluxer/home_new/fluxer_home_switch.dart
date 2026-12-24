// FluxerPlayer: el botón de arriba para cambiar entre el inicio de siempre y el
// nuevo. Con el mando se cambia desde el menú, los ajustes o los botones del nuevo.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../../ui/widgets/top_toolbar.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import 'fluxer_new_home.dart';

class FluxerHomeSwitch extends StatelessWidget {
  const FluxerHomeSwitch({super.key, required this.atTop});

  /// Solo se ve con Inicio arriba del todo.
  final ValueListenable<bool> atTop;

  static double _top(BuildContext context) {
    final position = GetIt.instance<UserPreferences>().get(UserPreferences.navbarPosition);
    if (PlatformDetection.useMobileUi) {
      return switch (position) {
        NavbarPosition.top => TopToolbar.heightFor(context) + 6,
        // A la altura del botón del menú.
        _ => MediaQuery.paddingOf(context).top + 10,
      };
    }
    return position == NavbarPosition.top ? 84 : 20;
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformDetection.isTV || !FluxerNewHome.offered) return const SizedBox.shrink();
    final s = FluxerStrings.of(context);
    final label = FluxerNewHome.enabled ? s.usualHome : s.newHome;
    return Positioned(
      top: _top(context),
      right: (PlatformDetection.useMobileUi ? 10 : 24) + MediaQuery.paddingOf(context).right,
      child: ListenableBuilder(
        listenable: Listenable.merge([atTop, NavigationLayout.trailerChromeListenable]),
        builder: (context, child) {
          final shown = atTop.value && !NavigationLayout.trailerHidesChrome;
          return IgnorePointer(
            ignoring: !shown,
            child: AnimatedOpacity(
              opacity: shown ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: child,
            ),
          );
        },
        // Que las flechas del teclado no se paren aquí: van por las filas.
        child: ExcludeFocus(
          child: Material(
            color: Colors.black.withValues(alpha: 0.55),
            shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => unawaited(FluxerNewHome.toggle()),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const Icon(Icons.swap_horiz_rounded, size: 20, color: Colors.white),
                    Text(
                      label,
                      style: const TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
