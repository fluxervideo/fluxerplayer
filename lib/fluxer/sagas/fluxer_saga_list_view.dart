// FluxerPlayer: lo que se ve en «SagaList» (fluxer_saga_list.dart). En la tele
// y el ordenador, a la izquierda la saga y la película elegida sobre su fondo,
// y a la derecha la lista; en el móvil, la saga arriba y la lista debajo. Si la
// saga tiene portada se entra con ella de fondo, sin ninguna película elegida.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import 'fluxer_sagas.dart';

class FluxerSagaListView extends StatefulWidget {
  const FluxerSagaListView({
    super.key,
    required this.saga,
    required this.onBack,
    required this.onOpen,
    required this.onPlay,
    required this.onOpenSaga,
  });

  final FluxerSaga saga;
  final VoidCallback onBack;
  final ValueChanged<FluxerSagaPart> onOpen;
  final ValueChanged<FluxerSagaPart> onPlay;
  final ValueChanged<FluxerSaga> onOpenSaga;

  /// Por cuál seguir: la que tiene a medias, o la primera sin ver detrás de
  /// la última vista.
  static int nextIndex(List<FluxerSagaPart> parts) {
    final started = parts.indexWhere((p) => p.progress > 0);
    if (started >= 0) return started;
    final last = parts.lastIndexWhere((p) => p.watched);
    bool pending(FluxerSagaPart p) => p.available && !p.watched;
    final after = parts.indexWhere(pending, last + 1);
    if (after >= 0) return after;
    final any = parts.indexWhere(pending);
    if (any >= 0) return any;
    return math.max(0, parts.indexWhere((p) => p.available));
  }

  @override
  State<FluxerSagaListView> createState() => _FluxerSagaListViewState();
}

class _FluxerSagaListViewState extends State<FluxerSagaListView> {
  final _listNode = FocusNode(debugLabel: 'sagaList');
  final _buttonNode = FocusNode(debugLabel: 'sagaListButton');
  final _scroll = ScrollController();

  /// La elegida: las películas y, detrás, las demás sagas.
  late int _index = FluxerSagaListView.nextIndex(_parts);
  /// En la portada: aún no hay ninguna elegida.
  late bool _onCover = _cover != null;
  String? _backdrop;
  Timer? _backdropWait;
  bool _placed = false;
  double _rowHeight = 0;
  double _headerHeight = 0;

  String? get _cover => _parts.isEmpty ? null : widget.saga.posterUrl;
  List<FluxerSagaPart> get _parts => widget.saga.parts;
  List<FluxerSaga> get _others => widget.saga.others;
  int get _count => _parts.length + _others.length;
  FluxerSagaPart? get _part => _index < _parts.length ? _parts[_index] : null;
  FluxerSaga? get _other => _index >= _parts.length && _index < _count ? _others[_index - _parts.length] : null;

  FluxerStrings get _s => FluxerStrings.of(context);
  Color get _bg => AppColorScheme.background;
  Color get _accent => AppColorScheme.accent;
  Color _ink([double alpha = 1]) => AppColorScheme.onBackground.withValues(alpha: alpha);

  @override
  void initState() {
    super.initState();
    _backdrop = _part?.backdropUrl ?? _parts.map((p) => p.backdropUrl).nonNulls.firstOrNull;
  }

  @override
  void didUpdateWidget(FluxerSagaListView old) {
    super.didUpdateWidget(old);
    if (_cover == null) _onCover = false;
    if (_onCover) _index = FluxerSagaListView.nextIndex(_parts);
    _index = _index.clamp(0, math.max(0, _count - 1));
  }

  @override
  void dispose() {
    _backdropWait?.cancel();
    _listNode.dispose();
    _buttonNode.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ── Elegir ──────────────────────────────────────────────────────────────────

  void _select(int index, {bool scroll = true}) {
    if (index < 0 || index >= _count) return;
    if (index != _index || _onCover) {
      if (_onCover) _listNode.requestFocus();
      setState(() {
        _index = index;
        _onCover = false;
      });
      // Pasando rápido no se carga el fondo de cada una.
      _backdropWait?.cancel();
      final url = _part?.backdropUrl;
      if (url != null && url != _backdrop) {
        _backdropWait = Timer(const Duration(milliseconds: 220), () {
          if (mounted) setState(() => _backdrop = url);
        });
      }
    }
    if (scroll) _reveal();
  }

  void _showCover() {
    _backdropWait?.cancel();
    setState(() {
      _onCover = true;
      _index = FluxerSagaListView.nextIndex(_parts);
    });
    _reveal();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _buttonNode.requestFocus();
    });
  }

  /// La elegida, en el centro de la lista.
  void _reveal({bool jump = false}) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final top = _index * _rowHeight + (_index >= _parts.length ? _headerHeight : 0);
    final target = (top - (position.viewportDimension - _rowHeight) / 2).clamp(0.0, position.maxScrollExtent);
    if (jump) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(target, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
    }
  }

  void _activate(int index) {
    if (index < _parts.length) {
      widget.onOpen(_parts[index]);
    } else if (index < _count) {
      widget.onOpenSaga(_others[index - _parts.length]);
    }
  }

  KeyEventResult _onListKey(FocusNode node, KeyEvent event) {
    if (isActivateKey(event)) {
      _activate(_index);
      return KeyEventResult.handled;
    }
    final key = event.logicalKey;
    if (!event.isActionable) return KeyEventResult.ignored;
    if (key.isDownKey) {
      _select(_onCover ? _index : _index + 1);
    } else if (key.isUpKey) {
      if (_index == 0 && !_onCover && _cover != null) {
        _showCover();
      } else if (!_onCover) {
        _select(_index - 1);
      }
    } else if (key.isLeftKey) {
      _buttonNode.requestFocus();
    } else if (key.pageDirection != 0) {
      if (!_onCover) {
        _select((_index + key.pageDirection * 5).clamp(0, _count - 1));
      } else if (key.pageDirection > 0) {
        _select(_index);
      }
    } else if (!key.isRightKey) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _onButtonKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (!event.isActionable || !key.isDirectional) return KeyEventResult.ignored;
    if (_onCover && (key.isRightKey || key.isDownKey)) {
      // De la portada, a la que le toca.
      _select(_index);
    } else if (key.isRightKey) {
      _listNode.requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 840 && box.maxHeight >= 460 && box.maxWidth > box.maxHeight
              ? _wide(box)
              : _tall(box),
        ),
      );

  // ── Tele y ordenador ────────────────────────────────────────────────────────

  Widget _wide(BoxConstraints box) {
    final s = math.min(box.maxHeight / 720, box.maxWidth / 1280).clamp(0.65, 1.8);
    final panelWidth = math.min(box.maxWidth * 0.47, 640 * s);
    final slant = 56 * s;
    _rowHeight = 112 * s;
    _headerHeight = 56 * s;
    if (!_placed) {
      _placed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _reveal(jump: true);
        (_onCover ? _buttonNode : _listNode).requestFocus();
      });
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(right: panelWidth - slant, child: _backdropImage(cover: _onCover)),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          right: panelWidth,
          child: SafeArea(
            right: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(52 * s, 36 * s, 20 * s, 40 * s),
              child: _side(s),
            ),
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: panelWidth,
          child: ClipPath(
            clipper: _SlantLeft(slant),
            child: ColoredBox(
              color: Color.alphaBlend(_ink(0.05), _bg),
              child: Focus(
                focusNode: _listNode,
                onKeyEvent: _onListKey,
                child: ListenableBuilder(
                  listenable: _listNode,
                  builder: (context, _) => ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: !PlatformDetection.isTV),
                    child: ListView.builder(
                      controller: _scroll,
                      padding: EdgeInsets.fromLTRB(slant + 8 * s, 24 * s, 28 * s, 24 * s),
                      itemCount: _count,
                      itemBuilder: (context, i) => _entry(i, s, wide: true),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// La saga arriba y la elegida abajo.
  Widget _side(double s) {
    final part = _part;
    final other = _other;
    final overview = part == null ? null : (part.item?.overview ?? part.overview);
    final note = part?.note(_s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!PlatformDetection.isTV)
          Transform.translate(
            offset: Offset(-12 * s, 0),
            child: IconButton(
              onPressed: widget.onBack,
              iconSize: 26 * s,
              tooltip: _s.back,
              color: _ink(),
              icon: const Icon(Icons.arrow_back),
            ),
          ),
        _title(eyebrow: 15 * s, name: 40 * s),
        SizedBox(height: 14 * s),
        ConstrainedBox(constraints: BoxConstraints(maxWidth: 440 * s), child: _progress(6 * s)),
        SizedBox(height: 8 * s),
        _summary(16 * s),
        SizedBox(height: 16 * s),
        Expanded(
          child: _onCover ? _coverSide(s) : LayoutBuilder(
            builder: (context, room) {
              final text = 16.5 * s;
              final line = MediaQuery.textScalerOf(context).scale(text) * 1.4;
              // Lo que queda tras el título, los datos y el botón.
              final lines = ((room.maxHeight - 190 * s) / line).floor().clamp(0, 5);
              return Align(
                alignment: Alignment.bottomLeft,
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  reverse: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        part?.title ?? other?.name ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 27 * s, fontWeight: FontWeight.w700, color: _ink(), height: 1.2),
                      ),
                      SizedBox(height: 6 * s),
                      Text(
                        part != null
                            ? [_meta(part), ?note].where((t) => t.isNotEmpty).join('  ·  ')
                            : _s.sagaMovies(other?.total ?? 0),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 16 * s, color: _ink(0.8), fontWeight: FontWeight.w600),
                      ),
                      if (lines > 0 && overview != null && overview.isNotEmpty) ...[
                        SizedBox(height: 10 * s),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 720 * s),
                          child: Text(
                            overview,
                            maxLines: lines,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: text, height: 1.4, color: _ink(0.85)),
                          ),
                        ),
                      ],
                      SizedBox(height: 18 * s),
                      Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        onKeyEvent: _onButtonKey,
                        child: _button(s, focusNode: _buttonNode),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// En la portada, solo el botón de la película que le toca.
  Widget _coverSide(double s) => Align(
        alignment: Alignment.bottomLeft,
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onButtonKey,
          child: _button(s, focusNode: _buttonNode, withTitle: true),
        ),
      );

  /// El fondo de la elegida o la portada de la saga.
  Widget _backdropImage({bool cover = false, bool tall = false}) {
    final url = _backdrop;
    cover = cover && _cover != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          layoutBuilder: (current, previous) =>
              Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: cover
              ? BoundedNetworkImage(
                  key: const ValueKey('cover'),
                  // Es vertical: de TMDb, algo más grande que la de las tarjetas.
                  imageUrl: _cover!.replaceFirst('image.tmdb.org/t/p/w500/', 'image.tmdb.org/t/p/w780/'),
                  alignment: const Alignment(0, -0.4),
                  minWidth: 500,
                  maxWidth: 1280,
                  errorBuilder: (_, _, _) => ColoredBox(color: _bg),
                )
              : url == null
              ? ColoredBox(key: const ValueKey(''), color: _bg)
              : BoundedNetworkImage(
                  key: ValueKey(url),
                  imageUrl: url,
                  minWidth: 640,
                  maxWidth: 1280,
                  errorBuilder: (_, _, _) => ColoredBox(color: _bg),
                ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                _bg.withValues(alpha: cover ? (tall ? 0.3 : 0.75) : 0.82),
                _bg.withValues(alpha: cover ? 0.1 : 0.5),
                _bg.withValues(alpha: cover ? (tall ? 0.45 : 0.1) : 0.5),
                _bg.withValues(alpha: cover ? (tall ? 0.96 : 0.6) : 0.96),
              ],
              stops: cover && !tall ? const [0.1, 0.5, 0.75, 1] : (cover ? const [0, 0.25, 0.5, 0.9] : const [0, 0.4, 0.5, 0.95]),
            ),
          ),
        ),
      ],
    );
  }

  // ── Móvil ───────────────────────────────────────────────────────────────────

  Widget _tall(BoxConstraints box) {
    final top = MediaQuery.paddingOf(context).top;
    final next = _parts.isEmpty ? null : _parts[FluxerSagaListView.nextIndex(_parts)];
    final side = math.max(16.0, (box.maxWidth - 720) / 2);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Stack(
            children: [
              Positioned.fill(child: _backdropImage(cover: true, tall: true)),
              Padding(
                padding: EdgeInsets.fromLTRB(side, top + 4, side, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Transform.translate(
                      offset: const Offset(-12, 0),
                      child: IconButton(
                        onPressed: widget.onBack,
                        tooltip: _s.back,
                        color: _ink(),
                        icon: const Icon(Icons.arrow_back),
                      ),
                    ),
                    // Con portada, sitio para verla.
                    SizedBox(
                      height: _cover == null
                          ? math.min(96, box.maxHeight * 0.1)
                          : (box.maxHeight * 0.32).clamp(96.0, 340.0),
                    ),
                    _title(eyebrow: 13, name: 29),
                    const SizedBox(height: 12),
                    _progress(5),
                    const SizedBox(height: 8),
                    _summary(14),
                    if (next != null && next.available) ...[
                      const SizedBox(height: 16),
                      SizedBox(width: double.infinity, child: _button(1, part: next, withTitle: true)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side - 8, 6, side - 8, 24 + MediaQuery.paddingOf(context).bottom),
          sliver: SliverList.builder(
            itemCount: _count,
            itemBuilder: (context, i) => _entry(i, 0.94, wide: false),
          ),
        ),
      ],
    );
  }

  // ── Piezas ──────────────────────────────────────────────────────────────────

  Widget _title({required double eyebrow, required double name}) {
    final text = widget.saga.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _s.saga.toUpperCase(),
          style: TextStyle(fontSize: eyebrow, fontWeight: FontWeight.w800, letterSpacing: eyebrow * 0.2, color: _accent),
        ),
        SizedBox(height: eyebrow * 0.2),
        Text(
          // Los nombres vienen como «trilogía de…».
          text.isEmpty ? text : text[0].toUpperCase() + text.substring(1),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: name, fontWeight: FontWeight.w800, color: _ink(), height: 1.12),
        ),
      ],
    );
  }

  /// Un tramo por película: llena si está vista; tenue si no la puede ver.
  Widget _progress(double height) {
    Widget bar(double value, {double base = 0.28}) => ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: LinearProgressIndicator(
            value: value,
            minHeight: height,
            color: _accent,
            backgroundColor: _ink(base),
          ),
        );
    if (_parts.length > 24) return bar(_parts.where((p) => p.watched).length / _parts.length);
    return Row(
      spacing: height * 0.7,
      children: [
        for (final p in _parts)
          Expanded(child: bar(p.watched ? 1 : p.progress, base: p.available ? 0.32 : 0.12)),
      ],
    );
  }

  Widget _summary(double size) {
    final have = _parts.where((p) => p.available).length;
    final watched = _parts.where((p) => p.watched).length;
    return Text(
      [
        have == _parts.length ? _s.sagaMovies(_parts.length) : _s.sagaMoviesCount(have, _parts.length),
        if (watched > 0) _s.sagaWatched(watched),
      ].join('  ·  '),
      style: TextStyle(fontSize: size, color: _ink(0.8)),
    );
  }

  static String _meta(FluxerSagaPart part) {
    final runtime = part.item?.runtime;
    final rating = part.item?.communityRating;
    final h = runtime?.inHours ?? 0;
    final m = runtime?.inMinutes.remainder(60) ?? 0;
    return [
      if (part.year != null) '${part.year}',
      if (runtime != null && runtime.inMinutes > 0) h > 0 ? '$h h $m min' : '$m min',
      if (rating != null && rating > 0) '★ ${rating.toStringAsFixed(1)}',
    ].join('  ·  ');
  }

  /// Lo que se puede hacer con la elegida (o con [part]).
  Widget _button(double s, {FluxerSagaPart? part, FocusNode? focusNode, bool withTitle = false}) {
    final shown = part ?? _part;
    final other = part == null ? _other : null;
    final (icon, label) = switch (shown) {
      null => (Icons.movie_filter_outlined, _s.sagaOpen),
      FluxerSagaPart(available: true) => (Icons.play_arrow_rounded, shown.progress > 0 ? _s.sagaResume : _s.sagaPlay),
      FluxerSagaPart(status: FluxerSagaStatus.missing) => (Icons.add_rounded, _s.sagaRequest),
      _ => (Icons.info_outline_rounded, _s.sagaMoreInfo),
    };
    return FilledButton.icon(
      focusNode: focusNode,
      onPressed: () => shown != null ? widget.onPlay(shown) : (other != null ? widget.onOpenSaga(other) : null),
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(_accent),
        foregroundColor: WidgetStatePropertyAll(AppColorScheme.onAccent),
        iconColor: WidgetStatePropertyAll(AppColorScheme.onAccent),
        iconSize: WidgetStatePropertyAll(24 * s),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 22 * s, vertical: 13 * s)),
        textStyle: WidgetStatePropertyAll(
          (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
              .copyWith(fontSize: 16 * s, fontWeight: FontWeight.w700),
        ),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10 * s))),
        side: WidgetStateProperty.resolveWith((states) => BorderSide(
              width: 3 * s,
              color: states.contains(WidgetState.focused) ? _ink() : Colors.transparent,
            )),
      ),
      icon: Icon(icon),
      label: Text(
        withTitle && shown != null ? '$label: ${shown.title}' : label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  /// Una línea de la lista: una película u otra saga.
  Widget _entry(int i, double s, {required bool wide}) {
    final isPart = i < _parts.length;
    final row = _ListRow(
      key: ValueKey(i),
      scale: s,
      selected: wide && !_onCover && i == _index,
      focused: wide && _listNode.hasFocus,
      onTap: () {
        if (wide) _select(i, scroll: false);
        _activate(i);
      },
      onHover: wide ? () => _select(i, scroll: false) : null,
      label: isPart ? _parts[i].title : _others[i - _parts.length].name,
      child: isPart ? _partRow(i, s) : _otherRow(_others[i - _parts.length], s),
    );
    if (i != _parts.length) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 56 * s,
          alignment: Alignment.bottomLeft,
          padding: EdgeInsets.only(left: 12 * s, bottom: 8 * s),
          child: Text(
            _s.sagaOthers,
            style: TextStyle(fontSize: 16 * s, fontWeight: FontWeight.w700, color: _ink(0.7)),
          ),
        ),
        row,
      ],
    );
  }

  Widget _partRow(int i, double s) {
    final part = _parts[i];
    final note = part.note(_s);
    return Row(
      children: [
        SizedBox(width: 46 * s, child: _number(i, s)),
        SizedBox(width: 10 * s),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 8 * s),
          child: _poster(part.poster, s, dim: !part.available, progress: part.progress),
        ),
        SizedBox(width: 16 * s),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                part.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18 * s,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: _ink(part.available ? 1 : 0.6),
                ),
              ),
              SizedBox(height: 4 * s),
              if (_meta(part) case final meta when meta.isNotEmpty)
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5 * s, color: _ink(0.65)),
                ),
              if (note != null)
                Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5 * s, color: _ink(0.65), fontStyle: FontStyle.italic),
                ),
            ],
          ),
        ),
        SizedBox(width: 12 * s),
      ],
    );
  }

  Widget _otherRow(FluxerSaga saga, double s) => Row(
        children: [
          SizedBox(width: 56 * s, child: Icon(Icons.movie_filter_outlined, size: 26 * s, color: _ink(0.6))),
          _poster(saga.parts.map((p) => p.poster).nonNulls.firstOrNull, s),
          SizedBox(width: 16 * s),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  saga.name.isEmpty ? '' : saga.name[0].toUpperCase() + saga.name.substring(1),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 18 * s, fontWeight: FontWeight.w700, height: 1.2, color: _ink()),
                ),
                SizedBox(height: 4 * s),
                Text(_s.sagaMovies(saga.total), style: TextStyle(fontSize: 14.5 * s, color: _ink(0.65))),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 26 * s, color: _ink(0.6)),
          SizedBox(width: 12 * s),
        ],
      );

  /// El número en la línea que une las películas: con una marca si está vista.
  Widget _number(int i, double s) {
    final part = _parts[i];
    Widget line(bool show, Color color) =>
        Expanded(child: Center(child: Container(width: 2 * s, color: show ? color : Colors.transparent)));
    Color between(int from) => _parts[from].watched ? _accent : _ink(0.2);
    final fill = part.watched ? _accent : Colors.transparent;
    return Column(
      children: [
        line(i > 0, i > 0 ? between(i - 1) : Colors.transparent),
        Container(
          width: 34 * s,
          height: 34 * s,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: fill,
            border: Border.all(
              width: 2 * s,
              color: part.watched || part.progress > 0 ? _accent : _ink(part.available ? 0.5 : 0.2),
            ),
          ),
          child: part.watched
              ? Icon(Icons.check_rounded, size: 21 * s, color: AppColorScheme.onAccent)
              : Text(
                  '${i + 1}',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: 14.5 * s,
                    fontWeight: FontWeight.w700,
                    color: _ink(part.available ? 1 : 0.5),
                  ),
                ),
        ),
        line(i < _parts.length - 1, between(i)),
      ],
    );
  }

  Widget _poster(String? url, double s, {bool dim = false, double progress = 0}) {
    final empty = ColoredBox(color: _ink(0.08));
    Widget image = url == null ? empty : OfflineAwareImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, _, _) => empty);
    // Las que no puede ver, en blanco y negro.
    if (dim) {
      image = Opacity(
        opacity: 0.6,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.2126, 0.7152, 0.0722, 0, 0, //
            0.2126, 0.7152, 0.0722, 0, 0, //
            0.2126, 0.7152, 0.0722, 0, 0, //
            0, 0, 0, 1, 0,
          ]),
          child: image,
        ),
      );
    }
    return SizedBox(
      width: 62 * s,
      height: 93 * s,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6 * s),
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            if (progress > 0)
              Align(
                alignment: Alignment.bottomCenter,
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 5 * s,
                  color: _accent,
                  backgroundColor: Colors.black54,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// El marco de una línea de la lista. En la lista ancha el foco es de toda la
/// lista; en la del móvil, de cada línea.
class _ListRow extends StatelessWidget {
  const _ListRow({
    super.key,
    required this.scale,
    required this.selected,
    required this.focused,
    required this.onTap,
    required this.onHover,
    required this.label,
    required this.child,
  });

  final double scale;
  final bool selected;
  final bool focused;
  final VoidCallback onTap;
  final VoidCallback? onHover;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12 * scale);
    final accent = AppColorScheme.accent;
    return SizedBox(
      height: 112 * scale,
      child: MouseRegion(
        // Solo si se mueve el ratón, no si se mueve la lista por debajo.
        onHover: onHover == null ? null : (_) => onHover!(),
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              canRequestFocus: onHover == null,
              mouseCursor: SystemMouseCursors.click,
              borderRadius: radius,
              onTap: onTap,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  color: selected ? accent.withValues(alpha: focused ? 0.22 : 0.1) : null,
                  border: Border.all(
                    width: 2.5 * scale,
                    color: selected && focused ? accent : Colors.transparent,
                  ),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El borde izquierdo inclinado de la lista.
class _SlantLeft extends CustomClipper<Path> {
  const _SlantLeft(this.slant);

  final double slant;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(slant, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_SlantLeft old) => old.slant != slant;
}
