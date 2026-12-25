// FluxerPlayer: al abrir una ficha, la carátula pulsada vuela y se convierte
// en ella; al volver, hace el camino contrario.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../ui/navigation/destinations.dart';
import 'fluxer_motion.dart';

/// La imagen de una tarjeta, de donde puede salir el vuelo. Ocupa el ancho de
/// [child] desde arriba, con [aspect].
class FluxerFlightSource extends StatefulWidget {
  const FluxerFlightSource({super.key, required this.image, required this.aspect, required this.focused, required this.child});

  /// La misma que dibuja la tarjeta. Null: no vuela.
  final Widget? image;
  final double aspect;

  /// Elegida con el mando o el teclado.
  final bool focused;
  final Widget child;

  @override
  State<FluxerFlightSource> createState() => _FluxerFlightSourceState();
}

class _FluxerFlightSourceState extends State<FluxerFlightSource> {
  static _FluxerFlightSourceState? _focused;
  static _FluxerFlightSourceState? _touched;
  static DateTime? _touchedAt;

  bool _away = false;

  /// La que se acaba de pulsar o, con el mando, la elegida.
  static _FluxerFlightSourceState? get _opening {
    final at = _touchedAt;
    final touched = at != null && DateTime.now().difference(at) < const Duration(seconds: 2) ? _touched : null;
    _touchedAt = null;
    final source = touched ?? _focused;
    return source != null && source.mounted && source.widget.image != null ? source : null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.focused) _focused = this;
  }

  @override
  void didUpdateWidget(FluxerFlightSource old) {
    super.didUpdateWidget(old);
    if (widget.focused) {
      _focused = this;
    } else if (identical(_focused, this)) {
      _focused = null;
    }
  }

  @override
  void dispose() {
    if (identical(_focused, this)) _focused = null;
    if (identical(_touched, this)) _touched = null;
    super.dispose();
  }

  Rect? _rectIn(RenderObject? page) {
    if (!mounted || page == null) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) return null;
    final size = Size(box.size.width, math.min(box.size.height, box.size.width / widget.aspect));
    return MatrixUtils.transformRect(box.getTransformTo(page), Offset.zero & size);
  }

  void _setAway(bool away) {
    if (mounted && _away != away) setState(() => _away = away);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) {
          _touched = this;
          _touchedAt = DateTime.now();
        },
        child: Opacity(opacity: _away ? 0 : 1, child: widget.child),
      );
}

class FluxerCardFlight {
  FluxerCardFlight._(this._source, this._image, this._aspect, this._rect);

  final _FluxerFlightSourceState _source;
  final Widget _image;
  final double _aspect;
  Rect _rect;

  static final _of = Expando<Object>();
  static const _none = Object();

  /// La transición de [route] si es una ficha que se abre desde su carátula;
  /// si no, null y se hace la de siempre.
  static Widget? transition(ModalRoute<Object?> route, BuildContext context, Animation<double> animation, Widget child) {
    final known = _of[route] ??= _begin(route, context) ?? _none;
    if (known is! FluxerCardFlight) return null;
    return _FlightLayer(key: const ValueKey('flight'), flight: known, animation: animation, child: child);
  }

  static FluxerCardFlight? _begin(ModalRoute<Object?> route, BuildContext context) {
    final name = route.settings.name ?? '';
    if (name != Destinations.itemDetail && !name.startsWith('/item/')) return null;
    final args = route.settings.arguments;
    if (args is Map && args['autoPlay'] == 'true') return null;
    final source = _FluxerFlightSourceState._opening;
    final page = Navigator.maybeOf(context)?.context.findRenderObject();
    if (source == null || !FluxerMotion.on(context) || page is! RenderBox || !page.hasSize) return null;
    final rect = source._rectIn(page);
    if (rect == null || !rect.overlaps(Offset.zero & page.size)) return null;
    return FluxerCardFlight._(source, source.widget.image!, source.widget.aspect, rect);
  }
}

class _FlightLayer extends StatefulWidget {
  const _FlightLayer({super.key, required this.flight, required this.animation, required this.child});

  final FluxerCardFlight flight;
  final Animation<double> animation;
  final Widget child;

  @override
  State<_FlightLayer> createState() => _FlightLayerState();
}

class _FlightLayerState extends State<_FlightLayer> {
  FluxerCardFlight get _flight => widget.flight;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onStatus);
    _later(() => _onStatus(widget.animation.status));
  }

  @override
  void didUpdateWidget(_FlightLayer old) {
    super.didUpdateWidget(old);
    if (identical(old.animation, widget.animation)) return;
    old.animation.removeStatusListener(_onStatus);
    widget.animation.addStatusListener(_onStatus);
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    final source = _flight._source;
    _later(() => source._setAway(false));
    super.dispose();
  }

  void _later(VoidCallback action) => WidgetsBinding.instance.addPostFrameCallback((_) => action());

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed || !mounted) {
      _flight._source._setAway(false);
      return;
    }
    // La tarjeta no se ve en su sitio mientras vuela.
    unawaited(Future.microtask(() => _flight._source._setAway(mounted && widget.animation.status.isAnimating)));
  }

  static double _part(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);

  late final _page = widget.animation.drive(_PageFade());

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(opacity: _page, child: widget.child),
          IgnorePointer(child: AnimatedBuilder(animation: widget.animation, builder: (context, _) => _card(context))),
        ],
      );

  Widget _card(BuildContext context) {
    final t = widget.animation.value;
    if (t <= 0 || t >= 1) return const SizedBox.shrink();
    final page = Navigator.maybeOf(context)?.context.findRenderObject();
    if (page is! RenderBox || !page.hasSize) return const SizedBox.shrink();
    final screen = page.size;
    final live = _flight._source._rectIn(page);
    if (live != null && live.overlaps(Offset.zero & screen)) _flight._rect = live;
    final from = _flight._rect;
    final aspect = _flight._aspect;
    final upright = screen.width < screen.height;
    // Grande, donde va a estar la ficha.
    var height = screen.height * (upright ? 0.5 : 0.8);
    var width = height * aspect;
    final most = screen.width * (upright ? 0.8 : 0.62);
    if (width > most) (width, height) = (most, most / aspect);
    final to = Rect.fromLTWH(
      upright ? (screen.width - width) / 2 : screen.width * 0.06,
      upright ? screen.height * 0.08 : (screen.height - height) / 2,
      width,
      height,
    );
    final rect = Rect.lerp(from, to, Curves.easeInOutCubic.transform(t))!;
    final radius = 8 + 10 * t;
    return Stack(
      children: [
        Positioned.fromRect(
          rect: rect,
          child: Opacity(
            opacity: 1 - _part(t, 0.5, 0.95),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              // Al tamaño de la tarjeta, que es como ya está cargada.
              child: FittedBox(fit: BoxFit.fill, child: SizedBox.fromSize(size: from.size, child: _flight._image)),
            ),
          ),
        ),
      ],
    );
  }
}

class _PageFade extends Animatable<double> {
  @override
  double transform(double t) => Curves.easeOut.transform(_FlightLayerState._part(t, 0.25, 0.85));
}
