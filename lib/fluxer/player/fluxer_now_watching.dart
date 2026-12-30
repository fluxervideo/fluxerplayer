// FluxerPlayer: el panel «Estás viendo», abajo a la izquierda del reproductor.
// Con el logo, si lo tiene, arriba a la izquierda. Sale solo unos segundos al empezar y acompaña a los controles, un poco más
// que ellos. Quien decide cuándo es el reproductor; aquí, los tiempos.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/aggregated_item.dart';
import '../fluxer_strings.dart';
import '../intro/fluxer_intro.dart';

class FluxerNowWatchingInfo {
  const FluxerNowWatchingInfo(this.title, this.detail);

  /// Película o serie.
  final String title;

  /// «2026 · 2 h 25 min» o «T1 · E3 · Nombre del episodio».
  final String detail;

  static const _live = {'TvChannel', 'LiveTvChannel', 'Program', 'LiveTvProgram'};

  /// Null si no hay nada que enseñar o es la tele en directo.
  static FluxerNowWatchingInfo? of(dynamic item, FluxerStrings strings, {Map<dynamic, dynamic>? offline}) {
    final (Map<dynamic, dynamic>? raw, String name) = switch (item) {
      AggregatedItem() => (item.rawData, item.name),
      Map() => (item, '${item['Name'] ?? ''}'),
      String() => (offline, '${offline?['Name'] ?? item.split('/').last}'),
      _ => (null, ''),
    };
    if (name.isEmpty || _live.contains(raw?['Type'])) return null;
    int? number(String key) => switch (raw?[key]) {
          final num n => n.toInt(),
          final String s => int.tryParse(s),
          _ => null,
        };
    final series = raw?['SeriesName'];
    if (series is String && series.isNotEmpty) {
      final season = number('ParentIndexNumber');
      final first = number('IndexNumber');
      final last = number('IndexNumberEnd');
      return FluxerNowWatchingInfo(
        series,
        [
          if (season != null && season > 0) strings.nowWatchingSeason(season),
          if (first != null) last != null && last > first ? 'E$first-$last' : 'E$first',
          name,
        ].join(' · '),
      );
    }
    final year = number('ProductionYear');
    final minutes = (number('RunTimeTicks') ?? 0) ~/ 600000000;
    return FluxerNowWatchingInfo(
      name,
      [
        if (year != null) '$year',
        if (minutes >= 60) '${minutes ~/ 60} h${minutes % 60 > 0 ? ' ${minutes % 60} min' : ''}',
        if (minutes > 0 && minutes < 60) '$minutes min',
      ].join(' · '),
    );
  }
}

/// Va dos veces en el reproductor: el sombreado debajo de los controles y el
/// texto encima. Las dos reciben lo mismo, así que van a la vez.
class FluxerNowWatching extends StatefulWidget {
  const FluxerNowWatching({
    super.key,
    required this.itemKey,
    required this.info,
    required this.playing,
    required this.controlsUp,
    required this.controlsHeight,
    this.logo,
    this.logoInset = 0,
    this.hidden = false,
    this.shade = false,
  });

  /// Lo enciende la app al arrancar. Apagado, el reproductor es el de Moonfin.
  static bool enabled = false;

  /// Lo que está puesto al empezar, y lo que aguanta tras irse los controles.
  static const alone = Duration(seconds: 3);
  static const afterControls = Duration(seconds: 1);

  static const _in = Duration(milliseconds: 700);
  static const _out = Duration(milliseconds: 350);

  /// Cambia con cada película o episodio: entonces vuelve a salir.
  final Object? itemKey;
  final FluxerNowWatchingInfo? info;

  /// El vídeo ya se ve y se mueve.
  final bool playing;
  final bool controlsUp;

  /// Lo que ocupan los controles de abajo: el texto va justo encima.
  final double controlsHeight;

  /// El logo de la película o la serie; con los controles, a la derecha de la
  /// flecha de volver, que ocupa [logoInset].
  final ImageProvider? logo;
  final double logoInset;

  /// Hay otra cosa en ese sitio (la vista previa al buscar, el siguiente…).
  final bool hidden;
  final bool shade;

  @override
  State<FluxerNowWatching> createState() => _FluxerNowWatchingState();
}

class _FluxerNowWatchingState extends State<FluxerNowWatching> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: FluxerNowWatching._in,
    reverseDuration: FluxerNowWatching._out,
  );
  Timer? _timer;
  bool _started = false;
  bool _lifted = false;

  @override
  void initState() {
    super.initState();
    FluxerIntro.current.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(FluxerNowWatching old) {
    super.didUpdateWidget(old);
    if (old.itemKey != widget.itemKey) _started = false;
    if (old.controlsUp && !widget.controlsUp) _hideIn(FluxerNowWatching.afterControls);
    _sync();
  }

  @override
  void dispose() {
    FluxerIntro.current.removeListener(_sync);
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  void _sync() {
    if (widget.controlsUp) {
      _timer?.cancel();
      _lifted = true;
      _anim.forward();
    }
    // Con la cortinilla puesta aún no ha empezado.
    if (_started || !widget.playing || FluxerIntro.current.value != null) return;
    _started = true;
    if (widget.controlsUp) return;
    if (_anim.isDismissed) _lifted = false;
    _anim.forward();
    _hideIn(FluxerNowWatching.alone);
  }

  void _hideIn(Duration time) {
    _timer?.cancel();
    _timer = Timer(time, () {
      if (mounted) _anim.reverse();
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    if (info == null) return const SizedBox.shrink();
    final logo = widget.logo;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _part(
            hidden: widget.hidden,
            builder: (context) => widget.shade
                ? Opacity(opacity: _anim.value, child: const CustomPaint(painter: _Shade(), size: Size.infinite))
                : MediaQuery.withNoTextScaling(child: _text(context, info)),
          ),
          // Con los controles no estorba a nada: no se va al buscar.
          if (logo != null)
            _part(
              hidden: widget.hidden && !widget.controlsUp,
              builder: (context) => widget.shade
                  ? Opacity(opacity: _anim.value, child: const CustomPaint(painter: _Shade(top: true), size: Size.infinite))
                  : _logo(context, logo),
            ),
        ],
      ),
    );
  }

  Widget _part({required bool hidden, required WidgetBuilder builder}) => AnimatedOpacity(
        opacity: hidden ? 0 : 1,
        duration: const Duration(milliseconds: 150),
        child: AnimatedBuilder(
          animation: _anim,
          builder: (context, _) => _anim.isDismissed ? const SizedBox.shrink() : builder(context),
        ),
      );

  Widget _logo(BuildContext context, ImageProvider logo) {
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final portrait = size.height > size.width;
    final side = math.max(24.0, size.width * .044);
    return Stack(
      children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          left: _lifted ? math.max(widget.logoInset > 0 ? 16.0 : 24.0, safe.left) + widget.logoInset : math.max(side, safe.left),
          top: safe.top + (_lifted ? 14 : math.max(20.0, size.height * .06)),
          child: Opacity(
            opacity: _anim.value,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: size.width * (portrait ? .42 : .26),
                maxHeight: (size.shortestSide * .12).clamp(44.0, 120.0),
              ),
              child: Image(
                image: logo,
                fit: BoxFit.contain,
                alignment: Alignment.topLeft,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _text(BuildContext context, FluxerNowWatchingInfo info) {
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final portrait = size.height > size.width;
    final big = (size.shortestSide * .054).clamp(24.0, 58.0);
    // Con los controles, alineado con su barra; solo, con más aire.
    final left = math.max(_lifted ? 24.0 : math.max(24.0, size.width * .044), safe.left);
    final bottom = _lifted ? widget.controlsHeight : safe.bottom + math.max(24.0, size.height * .085);

    TextStyle style(double fontSize, double weight, Color color) => TextStyle(
          fontFamily: 'Urbanist',
          fontVariations: [FontVariation('wght', weight)],
          fontWeight: weight >= 700 ? FontWeight.w700 : FontWeight.w600,
          fontSize: fontSize,
          height: 1.15,
          color: color,
          decoration: TextDecoration.none,
          shadows: const [Shadow(blurRadius: 12, offset: Offset(0, 2), color: Color(0xB3000000))],
        );

    // Cada línea entra desde la izquierda un poco después de la anterior; al
    // irse se apagan las tres juntas.
    Widget line(int order, Widget child) {
      if (_anim.status == AnimationStatus.reverse) return Opacity(opacity: _anim.value, child: child);
      final at = Interval(order * .18, order * .18 + .64, curve: Curves.easeOutCubic).transform(_anim.value);
      return Opacity(opacity: at, child: Transform.translate(offset: Offset((at - 1) * 36, 0), child: child));
    }

    return Stack(
      children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          left: left,
          bottom: bottom,
          width: portrait ? size.width - left - 24 : size.width * .62,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              line(
                0,
                Text(
                  FluxerStrings.of(context).nowWatching,
                  maxLines: 1,
                  style: style(math.max(13, big * .48), 700, const Color(0xFF2BE4FF)),
                ),
              ),
              line(
                1,
                Text(
                  info.title,
                  maxLines: size.shortestSide < 500 && !portrait ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: style(big, 800, Colors.white),
                ),
              ),
              if (info.detail.isNotEmpty)
                line(
                  2,
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      info.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style(math.max(14, big * .5), 600, const Color(0xFFE2E9F7)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Oscurece solo la esquina de abajo a la izquierda, sin borde; o, para el
/// logo, la de arriba y menos.
class _Shade extends CustomPainter {
  const _Shade({this.top = false});

  final bool top;

  @override
  void paint(Canvas canvas, Size size) {
    final width = math.max(size.width * .6, math.min(size.width, 420.0));
    final height = size.height * (top ? .34 : .48);
    canvas
      ..save()
      ..translate(0, top ? 0 : size.height)
      ..scale(width, top ? -height : height)
      ..drawRect(
        const Rect.fromLTRB(0, -1, 1, 0),
        Paint()
          ..shader = RadialGradient(
            colors: top
                ? const [Color(0x99000000), Color(0x55000000), Color(0x00000000)]
                : const [Color(0xCC000000), Color(0x88000000), Color(0x00000000)],
            stops: const [.1, .45, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Shade old) => old.top != top;
}
