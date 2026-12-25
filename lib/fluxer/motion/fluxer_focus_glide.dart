// FluxerPlayer: el marco de lo elegido es uno solo, que resbala de una tarjeta
// a otra. Mientras va, lo dibuja [FluxerFocusGlide] por encima de todo; al
// llegar, lo dibuja la propia tarjeta ([FluxerGlideRing]).

import 'package:flutter/material.dart';

import 'fluxer_motion.dart';

/// Envuelve la app.
class FluxerFocusGlide extends StatefulWidget {
  const FluxerFocusGlide({super.key, required this.child});

  final Widget child;

  @override
  State<FluxerFocusGlide> createState() => _FluxerFocusGlideState();
}

class _GlideScope extends InheritedWidget {
  const _GlideScope({required this.state, required super.child});

  final _FluxerFocusGlideState state;

  @override
  bool updateShouldNotify(_GlideScope old) => false;
}

class _FluxerFocusGlideState extends State<FluxerFocusGlide> with SingleTickerProviderStateMixin {
  static final _alive = <_FluxerFocusGlideState>{};
  static bool _watching = false;

  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _at?._land();
    });

  _FluxerGlideRingState? _at;
  DateTime? _left;
  Object? _page;

  /// Dónde se ha visto el marco por última vez, y cómo era.
  Rect? _rect;
  BoxDecoration? _look;
  Rect? _from;
  BoxDecoration? _fromLook;
  bool _on = false;

  @override
  void initState() {
    super.initState();
    _alive.add(this);
    if (_watching) return;
    _watching = true;
    // Al irse una tarjeta ya no se puede preguntar dónde estaba.
    WidgetsBinding.instance.addPersistentFrameCallback((_) {
      for (final state in _alive) {
        state._remember();
      }
    });
  }

  @override
  void dispose() {
    _alive.remove(this);
    _move.dispose();
    super.dispose();
  }

  void _remember() {
    final at = _at;
    if (at == null) return;
    final rect = _shown(at);
    if (rect != null) {
      _rect = rect;
      _look = at.widget.decoration;
    }
  }

  double get _t => Curves.easeOutCubic.transform(_move.value);

  /// Dónde está ahora el marco: en camino, entre medias.
  Rect? _shown(_FluxerGlideRingState ring) {
    final target = _rectOf(ring);
    return target == null || !_move.isAnimating || _from == null ? target : Rect.lerp(_from, target, _t);
  }

  Rect? _rectOf(_FluxerGlideRingState ring) {
    if (!ring.mounted || !mounted) return null;
    final box = ring.context.findRenderObject();
    final base = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || base == null) return null;
    return MatrixUtils.transformRect(box.getTransformTo(base), Offset.zero & box.size);
  }

  bool _arrive(_FluxerGlideRingState ring) {
    final page = ring.context.findAncestorWidgetOfExactType<PageStorage>()?.bucket;
    final left = _left;
    final straight = _at != null || (left != null && DateTime.now().difference(left) < const Duration(milliseconds: 150));
    final glides = straight && _rect != null && identical(page, _page) && _on;
    _at = ring;
    _page = page;
    if (!glides) {
      _move.stop();
      return false;
    }
    _from = _rect;
    _fromLook = _look;
    _move.forward(from: 0);
    return true;
  }

  void _leave(_FluxerGlideRingState ring) {
    if (!identical(_at, ring)) return;
    _at = null;
    _left = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    _on = FluxerMotion.on(context);
    return _GlideScope(
      state: this,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _GlidePainter(this)))),
        ],
      ),
    );
  }
}

class _GlidePainter extends CustomPainter {
  _GlidePainter(this.state) : super(repaint: state._move);

  final _FluxerFocusGlideState state;

  @override
  void paint(Canvas canvas, Size size) {
    final at = state._at;
    if (at == null || !state._move.isAnimating) return;
    final rect = state._shown(at);
    if (rect == null) return;
    final look = BoxDecoration.lerp(state._fromLook, at.widget.decoration, state._t) ?? at.widget.decoration;
    final painter = look.createBoxPainter();
    painter.paint(canvas, rect.topLeft, ImageConfiguration(size: rect.size, textDirection: TextDirection.ltr));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_GlidePainter old) => !identical(old.state, state);
}

/// El marco de una tarjeta. Solo está mientras se ve: con [focused], resbala
/// desde la anterior; si no (el ratón), sale donde está.
class FluxerGlideRing extends StatefulWidget {
  const FluxerGlideRing({super.key, required this.decoration, this.focused = true});

  final BoxDecoration decoration;
  final bool focused;

  @override
  State<FluxerGlideRing> createState() => _FluxerGlideRingState();
}

class _FluxerGlideRingState extends State<FluxerGlideRing> {
  _FluxerFocusGlideState? _scope;
  bool _coming = false;

  @override
  void initState() {
    super.initState();
    _scope = context.getInheritedWidgetOfExactType<_GlideScope>()?.state;
    if (widget.focused) _coming = _scope?._arrive(this) ?? false;
  }

  @override
  void didUpdateWidget(FluxerGlideRing old) {
    super.didUpdateWidget(old);
    if (old.focused == widget.focused) return;
    if (widget.focused) {
      _coming = _scope?._arrive(this) ?? false;
    } else {
      _scope?._leave(this);
      _coming = false;
    }
  }

  @override
  void dispose() {
    _scope?._leave(this);
    super.dispose();
  }

  void _land() {
    if (mounted && _coming) setState(() => _coming = false);
  }

  @override
  Widget build(BuildContext context) => _coming ? const SizedBox.expand() : DecoratedBox(decoration: widget.decoration, child: const SizedBox.expand());
}
