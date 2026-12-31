// FluxerPlayer: las medidas del inicio nuevo. Con sitio, las del diseño
// (1920 de ancho) a escala; en el móvil, las suyas. En el ordenador cuenta
// también el alto: en una pantalla muy ancha se ven más tarjetas, no más grandes.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/bottom_nav/bottom_navbar.dart';
import '../../util/platform_detection.dart';
import '../../ui/widgets/left_sidebar.dart';
import 'fluxer_phone_menu.dart';

class FluxerHomeMetrics {
  FluxerHomeMetrics._(this.size, this.safe, this.wide, this.k, this.posters, this.bottomBar, this.desktop);

  factory FluxerHomeMetrics.of(BuildContext context, Size size, UserPreferences prefs) {
    final wide = size.width >= 700;
    final least = PlatformDetection.isTV ? 0.5 : 0.62;
    final desktop = wide && PlatformDetection.useDesktopUi;
    final fit = desktop ? math.min(size.width / 1920, size.height / 1000) : size.width / 1920;
    final k = wide ? fit.clamp(least, 1.5) * prefs.get(UserPreferences.desktopUiScale).scaleFactor : 1.0;
    final posters = (prefs.get(UserPreferences.posterSize).portraitHeight / PosterSize.medium.portraitHeight).clamp(0.85, desktop ? 2.0 : 1.4);
    return FluxerHomeMetrics._(size, MediaQuery.paddingOf(context), wide, k, posters, BottomNavInsetScope.maybeOf(context) ?? 0, desktop);
  }

  final Size size;
  final EdgeInsets safe;

  /// Con sitio para la barra entera; si no, como en el móvil de pie.
  final bool wide;
  final double k;
  final double posters;

  /// En un ordenador y con sitio; ni tele ni móvil.
  final bool desktop;

  /// Lo que tapan los botones de abajo del móvil.
  final double bottomBar;

  /// [design] en grande y [phone] en el móvil.
  double pick(double design, double phone) => wide ? design * k : phone;

  /// En ordenador y tele, pasada la barra del menú.
  double get left => FluxerPhoneMenu.rail ? LeftSidebar.railWidth + pick(28, 12) : math.max(pick(72, 16), safe.left + 8);
  double get right => math.max(pick(72, 16), safe.right + 8);

  double get heroHeight => wide ? _wideHero : (size.height * 0.72).clamp(500.0, 720.0);

  /// Tumbado, que los botones de abajo no tapen la barra.
  double get _wideHero {
    final height = math.max(size.height * 0.6, 610 * k);
    return bottomBar == 0 ? height : math.min(height, math.max(300, size.height - bottomBar));
  }

  /// Las carátulas de los destacados: su ancho y lo que las separa.
  double get heroPoster => pick(140, 96);
  double get heroPosterGap => pick(20, 12);

  /// La barra de arriba, sin el margen del aparato.
  double get barHeight => pick(math.max(92, 44 / k), 52);

  /// Los iconos de arriba del móvil, que se van al bajar.
  double get iconsHeight => wide ? 0 : 48;

  /// Lo que ocupa arriba a la izquierda el botón del menú desplegable del móvil.
  double get menuButton => FluxerPhoneMenu.left ? LeftSidebar.mobileMenuExtent : 0;

  /// Las apaisadas (seguir viendo y recomendado), también con el tamaño elegido;
  /// enteras aunque el móvil sea estrecho.
  double get wideCard => math.min(pick(desktop ? 272 : 372, 250) * posters, size.width - left - right);
  double get wideCardHeight => wideCard * pick(210, 141) / pick(372, 250);
  double get posterHeight => pick(desktop ? 230 : 315, 171) * posters;

  /// El anuncio, en una pantalla muy ancha, no va de lado a lado.
  double get adWidth => desktop ? 1760 * k : double.infinity;

  /// Lo más alto que puede ser. En el ordenador no depende del tamaño elegido.
  double get adHeight => (desktop ? 315 * k : posterHeight) + 60;
  double get gap => pick(22, 12);
  double get sectionGap => math.max(18, pick(48, 24));
  double get title => math.max(15, pick(26, 19));
}
