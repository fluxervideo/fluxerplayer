// FluxerPlayer: la cabecera del inicio nuevo: un destacado a lo grande que va
// pasando, y las carátulas de todos. Los títulos son los del Hub.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/media_bar_slide_item.dart';
import '../../data/viewmodels/media_bar_view_model.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/media_bar.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../util/focus/dpad_keys.dart';
import '../fluxer_strings.dart';
import '../media_bar/fluxer_slider_view.dart';
import '../motion/fluxer_motion.dart';
import '../posters/fluxer_catalan_tag.dart';
import '../posters/fluxer_poster_info.dart';
import '../sound/fluxer_sounds.dart';
import '../theme/fluxer_decoration.dart';
import 'fluxer_new_home_metrics.dart';
import 'fluxer_phone_menu.dart';

const fluxerHomeGold = Color(0xFFE8B84A);

/// Cuál se ve, y cuándo pasa al siguiente.
class FluxerHeroController extends ChangeNotifier {
  FluxerHeroController(this.bar, this.prefs) {
    bar.addListener(_onItems);
    prefs.addListener(_onPrefs);
    _sync();
    _restart();
  }

  final MediaBarViewModel bar;
  final UserPreferences prefs;

  Timer? _timer;
  Timer? _wait;
  int _index = 0;
  String? _id;
  (bool, int)? _auto;
  final _pauses = <Object>{};

  /// La página ha bajado y ya no se ve.
  final away = ValueNotifier(false);

  /// La imagen de fondo: pasando rápido no se carga la de cada uno.
  String backdrop = '';

  List<MediaBarSlideItem> get items => bar.items;
  int get index => items.isEmpty ? 0 : _index.clamp(0, items.length - 1);
  MediaBarSlideItem? get item => items.isEmpty ? null : items[index];

  @override
  void dispose() {
    _timer?.cancel();
    _wait?.cancel();
    bar.removeListener(_onItems);
    prefs.removeListener(_onPrefs);
    away.dispose();
    super.dispose();
  }

  /// Parado mientras haya algún motivo ([why]).
  void pause(Object why, bool on) {
    final before = _pauses.isEmpty;
    on ? _pauses.add(why) : _pauses.remove(why);
    if (before != _pauses.isEmpty) _restart();
  }

  void _onPrefs() {
    final auto = (prefs.get(UserPreferences.mediaBarAutoAdvance), prefs.get(UserPreferences.mediaBarIntervalMs));
    if (auto != _auto) _restart();
  }

  void _restart() {
    _timer?.cancel();
    final auto = _auto = (prefs.get(UserPreferences.mediaBarAutoAdvance), prefs.get(UserPreferences.mediaBarIntervalMs));
    if (!auto.$1 || _pauses.isNotEmpty) return;
    _timer = Timer.periodic(Duration(milliseconds: math.max(3000, auto.$2)), (_) => _step(1));
  }

  /// Con otra lista, sigue en el mismo título si continúa en ella.
  void _sync() {
    if (items.isEmpty) return;
    final found = items.indexWhere((i) => i.itemId == _id);
    _index = found >= 0 ? found : 0;
    _id = items[_index].itemId;
    backdrop = items[_index].artUrl() ?? '';
  }

  void _onItems() {
    _sync();
    notifyListeners();
  }

  void _step(int delta) {
    if (items.length < 2) return;
    _index = (index + delta) % items.length;
    _id = items[_index].itemId;
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 220), () {
      backdrop = item?.artUrl() ?? '';
      notifyListeners();
    });
    notifyListeners();
  }

  void move(int delta) {
    _step(delta);
    if (items.length > 1) FluxerMenuSounds.moved();
    _restart();
  }

  void select(int index) {
    if (index != this.index) move(index - this.index);
  }
}

/// La imagen de detrás, que sube con la página.
class FluxerHeroBackdrop extends StatelessWidget {
  const FluxerHeroBackdrop({super.key, required this.hero, required this.metrics});

  final FluxerHeroController hero;
  final FluxerHomeMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final bg = AppColorScheme.background;
    final clear = bg.withValues(alpha: 0);
    Widget fade(Alignment from, Alignment to, List<(double, double)> stops) => Positioned(
          left: -1,
          right: -1,
          top: -1,
          bottom: -1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: from,
                end: to,
                colors: [for (final (_, alpha) in stops) alpha == 0 ? clear : bg.withValues(alpha: alpha)],
                stops: [for (final (at, _) in stops) at],
              ),
            ),
          ),
        );
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ListenableBuilder(
          listenable: hero,
          builder: (context, _) => Stack(
            fit: StackFit.expand,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 600),
                layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
                child: hero.backdrop.isEmpty
                    ? ColoredBox(key: const ValueKey(''), color: bg)
                    : _SlowZoom(
                        key: ValueKey(hero.backdrop),
                        hero: hero,
                        url: hero.backdrop,
                      ),
              ),
              if (metrics.wide) ...[
                fade(Alignment.centerLeft, Alignment.centerRight, const [(0, 0.92), (0.32, 0.55), (0.62, 0)]),
                fade(Alignment.topCenter, Alignment.bottomCenter, const [(0, 0.25), (0.2, 0), (0.55, 0), (0.88, 0.85), (1, 1)]),
              ] else
                fade(Alignment.topCenter, Alignment.bottomCenter, const [(0, 0.6), (0.2, 0.1), (0.3, 0), (0.6, 0.8), (0.78, 1), (1, 1)]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Se acerca muy despacio mientras se ve.
class _SlowZoom extends StatefulWidget {
  const _SlowZoom({super.key, required this.hero, required this.url});

  final FluxerHeroController hero;
  final String url;

  @override
  State<_SlowZoom> createState() => _SlowZoomState();
}

class _SlowZoomState extends State<_SlowZoom> with SingleTickerProviderStateMixin {
  late final _zoom = AnimationController(vsync: this, duration: const Duration(seconds: 14));
  late final _scale = _zoom.drive(Tween<double>(begin: 1, end: 1.13));

  @override
  void initState() {
    super.initState();
    widget.hero.away.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void dispose() {
    widget.hero.away.removeListener(_sync);
    _zoom.dispose();
    super.dispose();
  }

  void _sync() {
    if (!FluxerMotion.on(context)) {
      _zoom.value = 0;
    } else if (widget.hero.away.value) {
      _zoom.stop();
    } else if (!_zoom.isCompleted) {
      _zoom.forward();
    }
  }

  @override
  Widget build(BuildContext context) => ClipRect(
        child: OfflineAwareImage(
          imageUrl: widget.url,
          minDecodeWidth: 640,
          maxDecodeWidth: 1920,
          fadeInDuration: const Duration(milliseconds: 300),
          errorWidget: (_, _, _) => ColoredBox(color: AppColorScheme.background),
          // El zoom, dentro de la imagen y sin capas debajo: las capas se mueven
          // por píxeles enteros y, tan despacio, tiembla.
          imageBuilder: (_, image) => ScaleTransition(
            scale: _scale,
            alignment: const Alignment(0.3, -0.4),
            child: Image(
              image: image,
              fit: BoxFit.cover,
              alignment: const Alignment(0, -0.5),
              filterQuality: FilterQuality.low,
            ),
          ),
        ),
      );
}

/// Lo que se lee encima de la imagen, y las carátulas.
class FluxerHero extends StatefulWidget {
  const FluxerHero({
    super.key,
    required this.hero,
    required this.metrics,
    required this.focusNode,
    required this.onUp,
    required this.onDown,
  });

  final FluxerHeroController hero;
  final FluxerHomeMetrics metrics;
  final FocusNode focusNode;
  final bool Function() onUp;
  final bool Function() onDown;

  @override
  State<FluxerHero> createState() => _FluxerHeroState();
}

class _FluxerHeroState extends State<FluxerHero> {
  static const _longPress = Duration(milliseconds: 500);
  static const _dragStep = 90.0;

  bool _focused = false;
  bool _hovered = false;

  /// Con el mando o con el ratón, se ve igual.
  bool get _lit => _focused || _hovered;
  DateTime? _selectDown;
  double _drag = 0;

  FluxerHeroController get hero => widget.hero;

  @override
  void dispose() {
    hero.pause(this, false);
    super.dispose();
  }

  void _open({bool play = false}) {
    final item = hero.item;
    if (item != null) unawaited(context.push(MediaBar.destinationFor(item, autoPlay: play)));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (key.isSelectKey) {
      if (event is KeyDownEvent) {
        _selectDown = DateTime.now();
      } else if (event is KeyUpEvent) {
        final down = _selectDown;
        _selectDown = null;
        // Mantener OK: reproducir.
        if (down != null) _open(play: DateTime.now().difference(down) >= _longPress);
      }
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (key.isRightKey) {
      hero.move(1);
    } else if (key.isLeftKey) {
      final menu = FluxerPhoneMenu.enterRail;
      if (menu != null && hero.index == 0) {
        menu();
      } else {
        hero.move(-1);
      }
    } else if (key.isUpKey) {
      return widget.onUp() ? KeyEventResult.handled : KeyEventResult.ignored;
    } else if (key.isDownKey) {
      return widget.onDown() ? KeyEventResult.handled : KeyEventResult.ignored;
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        // Con el ratón encima no pasa sola: cambiaría lo que se está mirando.
        onEnter: (_) {
          hero.pause(this, true);
          setState(() => _hovered = true);
        },
        onExit: (_) {
          hero.pause(this, false);
          setState(() => _hovered = false);
        },
        cursor: SystemMouseCursors.click,
        child: Focus(
          focusNode: widget.focusNode,
          onKeyEvent: _onKey,
          onFocusChange: (focused) => setState(() {
            _selectDown = null;
            _focused = focused;
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _open,
            onHorizontalDragStart: (_) => _drag = 0,
            onHorizontalDragUpdate: (details) {
              _drag += details.primaryDelta ?? 0;
              if (_drag.abs() < _dragStep) return;
              final delta = _drag < 0 ? 1 : -1;
              _drag += delta * _dragStep;
              hero.move(delta);
            },
            onHorizontalDragEnd: (details) {
              // Un gesto corto y rápido también pasa uno.
              final speed = details.primaryVelocity ?? 0;
              if (speed.abs() > 300 && _drag.abs() > 15 && speed.sign == _drag.sign) hero.move(speed < 0 ? 1 : -1);
            },
            child: ListenableBuilder(
              listenable: hero,
              builder: (context, _) {
                final item = hero.item;
                if (item == null) return const SizedBox.expand();
                return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: widget.metrics.wide ? _wide(item) : _narrow(item));
              },
            ),
          ),
        ),
      );

  Widget _wide(MediaBarSlideItem item) {
    final m = widget.metrics;
    final k = m.k;
    return Padding(
      padding: EdgeInsets.only(left: m.left, right: m.right, top: m.safe.top + 20 * k, bottom: 18 * k),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: math.min(780 * k, m.size.width * 0.44),
            child: _HeroInfo(item: item, metrics: m, focused: _lit),
          ),
          SizedBox(width: 40 * k),
          Expanded(
            child: Align(
              alignment: Alignment.bottomRight,
              child: _HeroPosters(hero: hero, metrics: m, focused: _lit),
            ),
          ),
        ],
      ),
    );
  }

  Widget _narrow(MediaBarSlideItem item) {
    final m = widget.metrics;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Flexible(
          child: Padding(
            padding: EdgeInsets.only(left: m.left, right: m.right),
            child: _HeroInfo(item: item, metrics: m, focused: _lit),
          ),
        ),
        const SizedBox(height: 8),
        _HeroPosters(hero: hero, metrics: m, focused: _lit),
      ],
    );
  }
}

/// Año, nota, duración, calidad y resumen, bajo el logotipo.
class _HeroInfo extends StatelessWidget {
  const _HeroInfo({required this.item, required this.metrics, required this.focused});

  final MediaBarSlideItem item;
  final FluxerHomeMetrics metrics;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final wide = m.wide;
    final on = AppColorScheme.onBackground;
    final shadows = [Shadow(blurRadius: 8, color: AppColorScheme.background)];
    final meta = TextStyle(fontSize: math.max(12, m.pick(24, 15)), height: 1.2, fontWeight: FontWeight.w600, color: on, shadows: shadows);
    final runtime = item.itemType == 'Series' ? null : item.runtime;
    final rating = item.communityRating;
    final overview = (item.overview ?? '').trim();
    final comma = Localizations.localeOf(context).languageCode == 'es';
    final title = Text(
      item.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: wide ? TextAlign.start : TextAlign.center,
      style: TextStyle(fontSize: m.pick(64, 32), height: 1.05, fontWeight: FontWeight.w900, color: on, shadows: shadows),
    );
    final logo = item.logoUrl ?? '';
    // Al pasar a otro, los datos entran uno tras otro.
    Widget enter(int order, Widget child) => FluxerOnce(
          key: ValueKey('$order|${item.itemId}'),
          delay: Duration(milliseconds: 130 * order),
          duration: const Duration(milliseconds: 420),
          builder: (_, animation, child) => FluxerReveal(animation: animation, offset: const Offset(0, 16), child: child!),
          child: child,
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(
          FluxerStrings.of(context).newHomeFeatured,
          style: TextStyle(fontSize: math.max(12, m.pick(22, 14)), fontWeight: FontWeight.w700, color: fluxerHomeGold, shadows: shadows),
        ),
        SizedBox(height: m.pick(12, 6)),
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: m.pick(600, 290), maxHeight: m.pick(190, 120)),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
              child: logo.isEmpty
                  ? KeyedSubtree(key: ValueKey(item.itemId), child: title)
                  : Semantics(
                      key: ValueKey(logo),
                      label: item.title,
                      image: true,
                      child: FluxerShine(
                        child: OfflineAwareImage(
                          imageUrl: logo,
                          fit: BoxFit.contain,
                          alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
                          errorWidget: (_, _, _) => title,
                        ),
                      ),
                    ),
            ),
          ),
        ),
        SizedBox(height: m.pick(20, 12)),
        enter(1, Wrap(
          alignment: wide ? WrapAlignment.start : WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: m.pick(22, 14),
          children: [
            if (item.year != null) Text('${item.year}', style: meta),
            if (rating != null && rating > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(Icons.star_rounded, size: meta.fontSize! * 1.15, color: fluxerHomeGold),
                  Text(
                    comma ? rating.toStringAsFixed(1).replaceFirst('.', ',') : rating.toStringAsFixed(1),
                    style: meta.copyWith(color: fluxerHomeGold),
                  ),
                ],
              ),
            if (runtime != null && runtime.inMinutes > 0) Text(fluxerDuration(runtime), style: meta),
            if (item.itemType == 'Series' && item.genres.isNotEmpty) Text(item.genres.first, style: meta),
            if (!item.isExternal)
              FluxerQualityText(
                key: ValueKey('quality-${item.itemId}'),
                itemId: item.itemId,
                itemType: item.itemType,
                onlyCatalan: item.itemType == 'Series',
                catalan: meta.fontSize! * 1.3,
                builder: (quality) => Text(quality, style: meta),
              ),
          ],
        )),
        if (overview.isNotEmpty) ...[
          SizedBox(height: m.pick(14, 9)),
          enter(2, Text(
            overview,
            maxLines: wide ? 3 : 2,
            overflow: TextOverflow.ellipsis,
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: TextStyle(fontSize: math.max(12, m.pick(21, 14)), height: 1.42, color: on.withValues(alpha: 0.88), shadows: shadows),
          )),
        ],
      ],
    );
  }
}

/// «1 h 9 min».
String fluxerDuration(Duration d) {
  final minutes = d.inMinutes.remainder(60);
  return d.inHours > 0 ? '${d.inHours} h${minutes > 0 ? ' $minutes min' : ''}' : '${math.max(1, d.inMinutes)} min';
}

/// 4K, HD o SD, en cuanto se sabe.
class FluxerQualityText extends StatefulWidget {
  const FluxerQualityText({super.key, required this.itemId, required this.itemType, required this.builder, this.color, this.catalan, this.onlyCatalan = false});

  final String itemId;
  final String? itemType;
  final Widget Function(String quality) builder;

  /// Para pintarla con el color de la calidad.
  final Widget Function(String quality, Color back, Color ink)? color;

  /// Alto de la etiqueta «CAT» que va al lado si es en catalán.
  final double? catalan;

  /// Sin la calidad: solo la etiqueta «CAT».
  final bool onlyCatalan;

  @override
  State<FluxerQualityText> createState() => _FluxerQualityTextState();
}

class _FluxerQualityTextState extends State<FluxerQualityText> {
  FluxerPosterInfo? _info;

  @override
  void initState() {
    super.initState();
    if (!FluxerPosterInfo.enabled || !FluxerPosterInfo.appliesToType(widget.itemType)) return;
    final repo = FluxerPosterInfoRepository.instance;
    if (repo.isDone(widget.itemId)) {
      _info = repo.cached(widget.itemId);
      return;
    }
    unawaited(repo.get(widget.itemId).then((info) {
      if (mounted) setState(() => _info = info);
    }));
  }

  @override
  Widget build(BuildContext context) {
    final (text, back, ink) = switch (widget.onlyCatalan ? null : _info?.quality) {
      FluxerPosterQuality.uhd => ('4K', const Color(0xFFF5B800), Colors.black),
      FluxerPosterQuality.hd => ('HD', const Color(0xFF1E6FD9), Colors.white),
      FluxerPosterQuality.sd => ('SD', const Color(0xFF5B6270), Colors.white),
      null => ('', Colors.transparent, Colors.transparent),
    };
    final quality = text.isEmpty ? null : widget.color?.call(text, back, ink) ?? widget.builder(text);
    final height = widget.catalan;
    if (height == null || _info?.catalan != true) return quality ?? const SizedBox.shrink();
    final tag = FluxerCatalanTag(height: height);
    return quality == null ? tag : Row(mainAxisSize: MainAxisSize.min, spacing: height * 0.35, children: [quality, tag]);
  }
}

/// Las carátulas de los destacados, con la que se ve marcada y siempre a la
/// vista. Pulsar otra la enseña; pulsar la marcada abre su ficha.
class _HeroPosters extends StatelessWidget {
  const _HeroPosters({required this.hero, required this.metrics, required this.focused});

  final FluxerHeroController hero;
  final FluxerHomeMetrics metrics;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final items = hero.items;
    if (items.length < 2) return SizedBox(height: metrics.pick(0, 14));
    final wide = metrics.wide;
    final width = metrics.heroPoster;
    final gap = metrics.heroPosterGap;
    Widget strip(double side) => FluxerPosterStrip(
          items: items,
          index: hero.index,
          width: width,
          gap: gap,
          side: side,
          focused: focused,
          onOpen: (item) => unawaited(context.push(MediaBar.destinationFor(item))),
          onSelect: hero.select,
        );
    final height = width * 1.5 + gap * 2;
    if (!wide) return SizedBox(height: height, child: strip(metrics.left));
    return LayoutBuilder(
      builder: (context, box) {
        // Enteras, seis como mucho; si no caben dos, nada.
        final shown = math.min(math.min(items.length, 6), ((box.maxWidth - gap) / (width + gap)).floor());
        if (shown < 2) return const SizedBox.shrink();
        return SizedBox(
          width: shown * (width + gap) + gap,
          height: height,
          child: ClipPath(clipper: const FluxerPiecesClip(), child: strip(gap)),
        );
      },
    );
  }
}
