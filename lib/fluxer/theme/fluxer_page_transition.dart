// FluxerPlayer: cómo se pasa de una pantalla a otra. La velocidad es la de
// siempre (Ajustes de Moonfin).

import 'package:flutter/widgets.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/user_preferences.dart';
import '../fluxer_strings.dart';

enum FluxerPageTransition {
  fade,
  slide,
  zoom,
  none;

  static final preference = EnumPreference<FluxerPageTransition>(
    key: 'fluxer_page_transition',
    defaultValue: fade,
    values: values,
  );

  static FluxerPageTransition of(UserPreferences? prefs) => prefs?.get(preference) ?? fade;

  /// Null con el fundido, que lo dibuja su propio código.
  Widget? build(Animation<double> curved, Widget child) => switch (this) {
        fade => null,
        none => child,
        slide => SlideTransition(position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(curved), child: child),
        zoom => FadeTransition(
            opacity: curved,
            child: ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(curved), child: child),
          ),
      };

  String label(FluxerStrings s) => switch (this) {
        fade => s.transitionFade,
        slide => s.transitionSlide,
        zoom => 'Zoom',
        none => s.transitionNone,
      };
}
