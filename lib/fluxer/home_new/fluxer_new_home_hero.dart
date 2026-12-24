// FluxerPlayer: la cabecera del inicio nuevo: un destacado a lo grande que va
// pasando, y al lado la lista con su número. Los títulos son los del Hub.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/media_bar_slide_item.dart';
import '../../data/viewmodels/media_bar_view_model.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/media_bar.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../util/focus/dpad_keys.dart';
import '../fluxer_strings.dart';
import '../posters/fluxer_poster_info.dart';
import 'fluxer_new_home_metrics.dart';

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
                    : BoundedNetworkImage(
                        key: ValueKey(hero.backdrop),
                        imageUrl: hero.backdrop,
                        alignment: const Alignment(0, -0.5),
                        minWidth: 640,
                        maxWidth: 1920,
                        fadeInDuration: const Duration(milliseconds: 300),
                        errorBuilder: (_, _, _) => ColoredBox(color: bg),
                      ),
              ),
              if (metrics.wide) ...[
                fade(Alignment.centerLeft, Alignment.centerRight, const [(0, 0.92), (0.32, 0.55), (0.62, 0)]),
                fade(Alignment.topCenter, Alignment.bottomCenter, const [(0, 0.25), (0.2, 0), (0.55, 0), (0.88, 0.85), (1, 1)]),
              ] else
                fade(Alignment.topCenter, Alignment.bottomCenter, const [(0, 0.6), (0.2, 0.1), (0.38, 0), (0.78, 0.88), (0.95, 1), (1, 1)]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lo que se lee encima de la imagen, y la lista con los números.
class FluxerHero extends StatefulWidget {
  const FluxerHero({
    super.key,
    required this.hero,
    required this.metrics,
    required this.focusNode,
    required this.focusColor,
    required this.onUp,
    required this.onDown,
  });

  final FluxerHeroController hero;
  final FluxerHomeMetrics metrics;
  final FocusNode focusNode;
  final Color focusColor;
  final bool Function() onUp;
  final bool Function() onDown;

  @override
  State<FluxerHero> createState() => _FluxerHeroState();
}

class _FluxerHeroState extends State<FluxerHero> {
  static const _longPress = Duration(milliseconds: 500);
  static const _dragStep = 90.0;

  bool _focused = false;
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
      hero.move(-1);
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
        onEnter: (_) => hero.pause(this, true),
        onExit: (_) => hero.pause(this, false),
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
            child: _HeroInfo(item: item, metrics: m, focused: _focused),
          ),
          SizedBox(width: 40 * k),
          Expanded(
            child: Align(
              alignment: Alignment.bottomRight,
              child: _HeroRanking(hero: hero, metrics: m, focused: _focused, focusColor: widget.focusColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _narrow(MediaBarSlideItem item) {
    final m = widget.metrics;
    return Padding(
      padding: EdgeInsets.only(left: m.left, right: m.right),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Flexible(child: _HeroInfo(item: item, metrics: m, focused: _focused)),
          _HeroNumbers(hero: hero),
        ],
      ),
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
        SizedBox(height: m.pick(20, 12)),
        Wrap(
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
            if (!item.isExternal && item.itemType != 'Series')
              FluxerQualityText(
                key: ValueKey('quality-${item.itemId}'),
                itemId: item.itemId,
                itemType: item.itemType,
                builder: (quality) => Text(quality, style: meta),
              ),
          ],
        ),
        if (overview.isNotEmpty) ...[
          SizedBox(height: m.pick(14, 9)),
          Text(
            overview,
            maxLines: wide ? 3 : 2,
            overflow: TextOverflow.ellipsis,
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: TextStyle(fontSize: math.max(12, m.pick(21, 14)), height: 1.42, color: on.withValues(alpha: 0.88), shadows: shadows),
          ),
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
  const FluxerQualityText({super.key, required this.itemId, required this.itemType, required this.builder, this.color});

  final String itemId;
  final String? itemType;
  final Widget Function(String quality) builder;

  /// Para pintarla con el color de la calidad.
  final Widget Function(String quality, Color back, Color ink)? color;

  @override
  State<FluxerQualityText> createState() => _FluxerQualityTextState();
}

class _FluxerQualityTextState extends State<FluxerQualityText> {
  FluxerPosterQuality? _quality;

  @override
  void initState() {
    super.initState();
    if (!FluxerPosterInfo.enabled || !FluxerPosterInfo.appliesToType(widget.itemType)) return;
    final repo = FluxerPosterInfoRepository.instance;
    if (repo.isDone(widget.itemId)) {
      _quality = repo.cached(widget.itemId)?.quality;
      return;
    }
    unawaited(repo.get(widget.itemId).then((info) {
      if (mounted) setState(() => _quality = info?.quality);
    }));
  }

  @override
  Widget build(BuildContext context) {
    final (text, back, ink) = switch (_quality) {
      FluxerPosterQuality.uhd => ('4K', const Color(0xFFF5B800), Colors.black),
      FluxerPosterQuality.hd => ('HD', const Color(0xFF1E6FD9), Colors.white),
      FluxerPosterQuality.sd => ('SD', const Color(0xFF5B6270), Colors.white),
      null => ('', Colors.transparent, Colors.transparent),
    };
    if (text.isEmpty) return const SizedBox.shrink();
    return widget.color?.call(text, back, ink) ?? widget.builder(text);
  }
}

/// Los destacados con su número grande y su carátula, como en una lista de lo
/// más visto. El que se ve va marcado y siempre a la vista.
class _HeroRanking extends StatefulWidget {
  const _HeroRanking({required this.hero, required this.metrics, required this.focused, required this.focusColor});

  final FluxerHeroController hero;
  final FluxerHomeMetrics metrics;
  final bool focused;
  final Color focusColor;

  @override
  State<_HeroRanking> createState() => _HeroRankingState();
}

class _HeroRankingState extends State<_HeroRanking> {
  final _scroll = ScrollController();
  int? _shown;

  double get _poster => 200 * widget.metrics.k;

  /// Los de dos cifras necesitan más sitio.
  double _cell(int i) => _poster * (i < 9 ? 1.12 : 1.5);

  double _offsetOf(int i) {
    var x = 0.0;
    for (var n = 0; n < i; n++) {
      x += _cell(n);
    }
    return x;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _follow(double width) {
    final index = widget.hero.index;
    if (index == _shown) return;
    final first = _shown == null;
    _shown = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final target = (_offsetOf(index) + _cell(index) / 2 - width / 2).clamp(0.0, _scroll.position.maxScrollExtent);
      if (first) {
        _scroll.jumpTo(target);
      } else {
        unawaited(_scroll.animateTo(target, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.hero.items;
    if (items.length < 2) return const SizedBox.shrink();
    final k = widget.metrics.k;
    final height = _poster + 24 * k;
    return LayoutBuilder(
      builder: (context, box) {
        // Celdas enteras, cinco como mucho; con menos de dos, nada.
        final cells = math.min(math.min(items.length, 5), ((box.maxWidth - 12 * k) / _cell(0)).floor());
        if (cells < 2) return const SizedBox.shrink();
        final width = _offsetOf(cells) + 12 * k;
        _follow(width);
        return SizedBox(
          width: width,
          height: height,
          child: ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: 6 * k, vertical: 12 * k),
            itemCount: items.length,
            itemExtentBuilder: (i, _) => i < items.length ? _cell(i) : null,
            itemBuilder: (context, i) => _cellView(items[i], i),
          ),
        );
      },
    );
  }

  Widget _cellView(MediaBarSlideItem item, int i) {
    final selected = i == widget.hero.index;
    final radius = BorderRadius.circular(_poster * 0.05);
    return Semantics(
      button: true,
      selected: selected,
      label: '${i + 1}. ${item.title}',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // El que ya se ve, se abre.
          onTap: () => selected
              ? unawaited(context.push(MediaBar.destinationFor(item)))
              : widget.hero.select(i),
          child: AnimatedOpacity(
            opacity: selected ? 1 : 0.72,
            duration: const Duration(milliseconds: 200),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  bottom: -_poster * 0.1,
                  child: Text(
                    '${i + 1}',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: _poster * 0.92,
                      height: 1,
                      letterSpacing: -_poster * 0.06,
                      fontWeight: FontWeight.w900,
                      color: AppColorScheme.accent,
                      shadows: [Shadow(blurRadius: 6, color: AppColorScheme.background.withValues(alpha: 0.7))],
                    ),
                  ),
                ),
                Positioned(
                  right: _poster * 0.06,
                  top: 0,
                  bottom: 0,
                  width: _poster * 2 / 3,
                  child: AnimatedScale(
                    scale: selected ? 1.05 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: AppColorScheme.surface,
                        borderRadius: radius,
                        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 8)],
                      ),
                      foregroundDecoration: BoxDecoration(
                        borderRadius: radius,
                        border: selected
                            ? Border.all(color: widget.focused ? widget.focusColor : Colors.white.withValues(alpha: 0.85), width: widget.focused ? 3 : 2)
                            : null,
                      ),
                      child: (item.posterUrl ?? '').isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Text(item.title, maxLines: 4, textAlign: TextAlign.center, style: TextStyle(fontSize: _poster * 0.08)),
                              ),
                            )
                          : BoundedNetworkImage(
                              imageUrl: item.posterUrl!,
                              maxWidth: 320,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// En el móvil, solo los números; el que se ve, más grande.
class _HeroNumbers extends StatelessWidget {
  const _HeroNumbers({required this.hero});

  final FluxerHeroController hero;

  @override
  Widget build(BuildContext context) {
    final count = hero.items.length;
    if (count < 2) return const SizedBox(height: 14);
    final shown = math.min(count, 7);
    final first = (hero.index - shown ~/ 2).clamp(0, count - shown);
    return SizedBox(
      height: 46,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = first; i < first + shown; i++)
            Semantics(
              button: true,
              selected: i == hero.index,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => hero.select(i),
                child: SizedBox(
                  width: 34,
                  height: 46,
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      style: DefaultTextStyle.of(context).style.copyWith(
                            fontSize: i == hero.index ? 32 : 17,
                            height: 1,
                            fontWeight: FontWeight.w900,
                            color: i == hero.index ? AppColorScheme.accent : AppColorScheme.onBackground.withValues(alpha: 0.6),
                          ),
                      child: Text('${i + 1}', textScaler: TextScaler.noScaling),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
