// FluxerPlayer: la decoración de un tema Fluxer: dos esquinas que no se
// estiran, una tira que se repite a lo ancho, un fondo y un adorno de panel.
// Así vale para cualquier ancho de pantalla.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../../ui/widgets/offline_aware_image.dart';
import 'fluxer_themes.dart';

class FluxerDecoration {
  const FluxerDecoration._({this.left, this.right, this.top, this.background, this.panel, this.avatar, this.cards, required this.scale, required this.opacity, required this.home, required this.settings});

  /// El usuario puede apagarlas todas, del tema que sean, en este aparato.
  static final enabledPreference = Preference<bool>(key: 'fluxer_theme_decoration', defaultValue: true);

  final String? left;
  final String? right;
  final String? top;
  final String? background;
  final String? panel;

  /// Lo que se pone encima del avatar (un gorro, unas orejas…).
  final String? avatar;

  /// La lámina con las piezas de las carátulas.
  final String? cards;
  final double scale;
  final double opacity;
  final bool home;
  final bool settings;

  /// Null si el tema no trae ninguna.
  static FluxerDecoration? parse(Map<String, dynamic> options) {
    String? url(String key) => switch (options[key]) {
          final String url when url.startsWith('https://') => url,
          _ => null,
        };
    final result = FluxerDecoration._(
      left: url('decorationLeft'),
      right: url('decorationRight'),
      top: url('decorationTop'),
      background: url('decorationBackground'),
      panel: url('decorationPanel'),
      avatar: url('decorationAvatar'),
      cards: url('decorationCards'),
      scale: switch (options['decorationSize']) { 'small' => 0.72, 'large' => 1.3, _ => 1 },
      opacity: switch (options['decorationOpacity']) { final num value => (value / 100).clamp(0.1, 1).toDouble(), _ => 1 },
      home: options['decorationHome'] != false,
      settings: options['decorationSettings'] != false,
    );
    return result.urls.isEmpty ? null : result;
  }

  List<String> get urls => [?left, ?right, ?top, ?background, ?panel, ?avatar, ?cards];

  /// La del tema puesto, si el usuario no la ha quitado.
  static FluxerDecoration? get active =>
      GetIt.instance<UserPreferences>().get(enabledPreference) ? FluxerThemes.decoration : null;

  static FluxerDecoration? get inSettings => switch (active) {
        final decoration? when decoration.settings => decoration,
        _ => null,
      };

  @visibleForTesting
  static ImageProvider Function(String url)? debugImage;

  static Widget _image(String url, {double? height, BoxFit? fit, Alignment alignment = Alignment.center, ImageRepeat repeat = ImageRepeat.noRepeat}) => Builder(
        builder: (context) => Image(
          image: debugImage?.call(url) ??
              offlineAwareImageProvider(url, maxHeight: height == null ? null : (height * MediaQuery.devicePixelRatioOf(context)).ceil()),
          fit: fit,
          alignment: alignment,
          repeat: repeat,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      );
}

/// Las piezas de la ventana. Nunca recibe toques ni foco.
class FluxerDecorationLayer extends StatelessWidget {
  const FluxerDecorationLayer.home({super.key, required ValueNotifier<bool> this.atTop});
  const FluxerDecorationLayer.settings({super.key}) : atTop = null;

  /// Inicio: solo arriba del todo; al bajar por las filas se va.
  final ValueNotifier<bool>? atTop;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: GetIt.instance<UserPreferences>(),
        builder: (context, _) {
          final decoration = FluxerDecoration.active;
          final atTop = this.atTop;
          if (decoration == null || !(atTop == null ? decoration.settings : decoration.home)) return const SizedBox.shrink();
          // Con el menú a la izquierda, esa esquina es del menú.
          final withLeft = atTop == null || NavigationLayout.positionNotifier.value != NavbarPosition.left;
          final pieces = LayoutBuilder(builder: (context, box) => _pieces(decoration, box.biggest, withLeft: withLeft, withBackground: atTop == null));
          return IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: atTop == null
                    ? pieces
                    : ListenableBuilder(
                        listenable: Listenable.merge([atTop, NavigationLayout.trailerChromeListenable]),
                        builder: (context, child) {
                          final show = atTop.value && !NavigationLayout.trailerHidesChrome;
                          return AnimatedSlide(
                            offset: show ? Offset.zero : const Offset(0, -0.12),
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOutCubic,
                            child: AnimatedOpacity(opacity: show ? 1 : 0, duration: const Duration(milliseconds: 250), child: child),
                          );
                        },
                        child: pieces,
                      ),
              ),
            ),
          );
        },
      );

  Widget _pieces(FluxerDecoration d, Size size, {required bool withLeft, required bool withBackground}) {
    // Según la altura, con tope; en el móvil manda el ancho.
    final corner = math.min(math.min(size.height * 0.28, 250), size.width * 0.3) * d.scale;
    // Que no llegue a los textos de la barra de arriba.
    final strip = math.min(corner * 0.34, 52.0);
    Widget at(Alignment alignment, String url) => Align(
          alignment: alignment,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: size.width * 0.45, maxHeight: corner),
            child: FluxerDecoration._image(url, height: corner, fit: BoxFit.contain, alignment: alignment),
          ),
        );
    return Opacity(
      opacity: d.opacity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (withBackground)
            if (d.background case final url?) FluxerDecoration._image(url, height: size.height, fit: BoxFit.cover),
          if (withLeft)
            if (d.left case final url?) at(Alignment.topLeft, url),
          if (d.right case final url?) at(Alignment.topRight, url),
          // Las luces, por delante de las ramas.
          if (d.top case final url?)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: strip,
              child: FluxerDecoration._image(url, height: strip, fit: BoxFit.fitHeight, alignment: Alignment.topCenter, repeat: ImageRepeat.repeatX),
            ),
        ],
      ),
    );
  }
}

/// El adorno en la esquina de [child], asomando un poco.
class FluxerPanelDecoration extends StatelessWidget {
  const FluxerPanelDecoration({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: GetIt.instance<UserPreferences>(),
        child: child,
        builder: (context, child) {
          final decoration = FluxerDecoration.active;
          final url = decoration?.panel;
          final size = 92.0 * (decoration?.scale ?? 1);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              child!,
              if (url != null)
                Positioned(
                  top: -12,
                  right: -10,
                  width: size,
                  height: size,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: decoration!.opacity,
                        child: FluxerDecoration._image(url, height: size, fit: BoxFit.contain, alignment: Alignment.topRight),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

/// El adorno del tema encima de un avatar redondo de [size]. La imagen es
/// cuadrada y mide vez y media el avatar: el avatar es el círculo de abajo en
/// el centro, y lo de alrededor asoma por arriba y por los lados.
class FluxerAvatarDecoration extends StatelessWidget {
  const FluxerAvatarDecoration({super.key, required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!GetIt.instance.isRegistered<UserPreferences>()) return child;
    return ListenableBuilder(
      listenable: GetIt.instance<UserPreferences>(),
      child: child,
      builder: (context, child) {
        final decoration = FluxerDecoration.active;
        final url = decoration?.avatar;
        if (decoration == null || url == null) return child!;
        return SizedBox.square(
          dimension: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: child!),
              Positioned(
                left: -size * 0.25,
                top: -size * 0.5,
                width: size * 1.5,
                height: size * 1.5,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: decoration.opacity,
                      child: FluxerDecoration._image(url, height: size * 1.5, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Las piezas (nieve, telarañas…) que asoman por arriba de las carátulas del
/// inicio. Todas van en una sola imagen, una debajo de otra, en huecos de 3:1.
abstract final class FluxerCardPieces {
  static final _sheet = ValueNotifier<ui.Image?>(null);
  static UserPreferences? _prefs;
  static String? _url;
  static ImageStream? _stream;
  static final _listener = ImageStreamListener((image, _) => _sheet.value = image.image, onError: (_, _) {});

  /// Cuál le toca: siempre la misma a cada título, y nunca la de al lado.
  static int seed(String itemId, int index) {
    var hash = 0;
    for (final unit in itemId.codeUnits) {
      hash = (hash * 31 + unit) & 0x3FFFFFFF;
    }
    // Para que ids muy parecidos no den la misma.
    for (final mix in const [0x45D9F3, 0x119DE1]) {
      hash = ((hash ^ hash >> 15) * mix) & 0x3FFFFFFF;
    }
    return (hash ^ hash >> 15) * 2 + index % 2;
  }

  @visibleForTesting
  static int pick(int seed, int count) {
    final pairs = count ~/ 2;
    return pairs == 0 ? 0 : (seed ~/ 2 % pairs) * 2 + seed % 2;
  }

  static void _sync() {
    final decoration = FluxerDecoration.active;
    final url = decoration != null && decoration.home ? decoration.cards : null;
    if (url == _url) return;
    _url = url;
    _stream?.removeListener(_listener);
    _stream = null;
    _sheet.value = null;
    if (url == null) return;
    final provider = FluxerDecoration.debugImage?.call(url) ?? offlineAwareImageProvider(url);
    _stream = provider.resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  /// La pieza, encima de una carátula de [aspect] (ancho entre alto). Al
  /// ponerse apaisada se va.
  static Widget over(int seed, {double aspect = 2 / 3}) {
    if (!GetIt.instance.isRegistered<UserPreferences>()) return const SizedBox.shrink();
    final prefs = GetIt.instance<UserPreferences>();
    if (!identical(prefs, _prefs)) {
      _prefs?.removeListener(_sync);
      _prefs = prefs..addListener(_sync);
      _sync();
    }
    final opacity = ((1.25 - aspect) / 0.35).clamp(0.0, 1.0);
    return Positioned.fill(
      child: IgnorePointer(child: CustomPaint(painter: _CardPiecePainter(seed, opacity, _sheet))),
    );
  }
}

/// Recorta por los lados y por abajo, pero deja asomar las piezas por arriba,
/// a partir de [left].
class FluxerPiecesClip extends CustomClipper<Path> {
  const FluxerPiecesClip({this.left = 0});

  final double left;

  @override
  Path getClip(Size size) => Path()
    ..addRect(Offset.zero & size)
    ..addRect(Rect.fromLTRB(left, -60, size.width, 1));

  @override
  bool shouldReclip(FluxerPiecesClip old) => old.left != left;
}

class _CardPiecePainter extends CustomPainter {
  _CardPiecePainter(this.seed, this.opacity, this.sheet) : super(repaint: sheet);

  final int seed;
  final double opacity;
  final ValueNotifier<ui.Image?> sheet;

  /// Dónde queda el borde de arriba de la carátula en cada hueco.
  static const _edge = 80 / 128;

  @override
  void paint(Canvas canvas, Size size) {
    final image = sheet.value;
    if (image == null || opacity == 0 || size.isEmpty) return;
    final cell = image.width / 3;
    final count = (image.height / cell).round();
    if (count == 0) return;
    final piece = FluxerCardPieces.pick(seed, count);
    // Un poco más ancha que la carátula: la abraza.
    final width = size.width * 1.04;
    final height = width / 3;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, piece * cell, image.width.toDouble(), cell),
      Rect.fromLTWH((size.width - width) / 2, -height * _edge, width, height),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, opacity),
    );
  }

  @override
  bool shouldRepaint(_CardPiecePainter old) => old.seed != seed || old.opacity != opacity;
}
