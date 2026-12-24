// FluxerPlayer: las medidas del inicio nuevo. Con sitio, las del diseño
// (1920 de ancho) a escala; en el móvil, las suyas.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../util/platform_detection.dart';

class FluxerHomeMetrics {
  FluxerHomeMetrics._(this.size, this.safe, this.wide, this.k, this.posters);

  factory FluxerHomeMetrics.of(BuildContext context, Size size, UserPreferences prefs) {
    final wide = size.width >= 700;
    final least = PlatformDetection.isTV ? 0.5 : 0.62;
    final k = wide ? (size.width / 1920).clamp(least, 1.5) * prefs.get(UserPreferences.desktopUiScale).scaleFactor : 1.0;
    final posters = (prefs.get(UserPreferences.posterSize).portraitHeight / PosterSize.medium.portraitHeight).clamp(0.85, 1.4);
    return FluxerHomeMetrics._(size, MediaQuery.paddingOf(context), wide, k, posters);
  }

  final Size size;
  final EdgeInsets safe;

  /// Con sitio para la barra entera; si no, como en el móvil de pie.
  final bool wide;
  final double k;
  final double posters;

  /// [design] en grande y [phone] en el móvil.
  double pick(double design, double phone) => wide ? design * k : phone;

  double get left => math.max(pick(72, 16), safe.left + 8);
  double get right => math.max(pick(72, 16), safe.right + 8);

  double get heroHeight => wide ? math.max(size.height * 0.6, 610 * k) : (size.height * 0.62).clamp(430.0, 640.0);

  /// La barra de arriba, sin el margen del aparato.
  double get barHeight => pick(math.max(92, 44 / k), 52);

  /// Los iconos de arriba del móvil, que se van al bajar.
  double get iconsHeight => wide ? 0 : 48;

  double get wideCard => pick(372, 250);
  double get wideCardHeight => pick(210, 141);
  double get posterHeight => pick(315, 171) * posters;
  double get gap => pick(22, 12);
  double get sectionGap => math.max(18, pick(48, 24));
  double get title => math.max(15, pick(26, 19));
}
