// FluxerPlayer: estilo «Kayrousel» de la barra de inicio, que no llena la pantalla: arriba
// la imagen con los datos de la elegida, los botones y los puntos; abajo, los
// destacados. Con los colores del tema. Aquí, lo que se ve; el mando, el ratón
// y el paso solo, en fluxer_media_bar_widget.dart.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/media_bar_slide_item.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../util/focus/input_mode_tracker.dart';
import '../fluxer_strings.dart';
import '../posters/fluxer_poster_info.dart';
import '../theme/fluxer_decoration.dart';

/// Dónde está el mando dentro de la barra.
enum FluxerSliderSpot { posters, play, info }

class FluxerSliderView extends StatelessWidget {
  const FluxerSliderView({
    super.key,
    required this.items,
    required this.index,
    this.backdrops = const [],
    this.focused = false,
    this.spot = FluxerSliderSpot.posters,
    this.leftInset = 0,
    this.bottomInset = 0,
    this.onOpen,
    this.onPlay,
    this.onSelect,
  });

  final List<MediaBarSlideItem> items;
  final int index;

  /// Los fondos, del que se va al que llega. Vacío: el de la elegida.
  final List<String> backdrops;

  final bool focused;
  final FluxerSliderSpot spot;
  final double leftInset;
  final double bottomInset;
  final ValueChanged<MediaBarSlideItem>? onOpen;
  final ValueChanged<MediaBarSlideItem>? onPlay;
  final ValueChanged<int>? onSelect;

  MediaBarSlideItem get _item => items[index];

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: LayoutBuilder(
          builder: (context, box) => _build(
            context,
            box,
            wide: box.maxWidth >= 600 && box.maxWidth > box.maxHeight * 1.1,
          ),
        ),
      );

  Widget _build(BuildContext context, BoxConstraints box, {required bool wide}) {
    final bg = AppColorScheme.background;
    final s = wide ? (box.maxHeight / 560).clamp(0.56, 1.8) : 1.0;
    final side = leftInset + (wide ? 40 * s : 20);
    final poster = wide ? 118 * s : 96.0;
    final header = wide ? math.max(17.0, 20 * s) : 18.0;
    // Título, aire para el brillo del foco y pósteres.
    final headerHeight = MediaQuery.textScalerOf(context).scale(header) * 1.3;
    final gap = wide ? 12 * s : 12.0;
    final stripHeight = poster * 1.5 + gap * 2;
    final rowHeight = headerHeight + stripHeight + bottomInset;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Tapa lo que haya detrás y se funde con la fila siguiente.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [bg, bg, bg.withValues(alpha: 0)],
              stops: const [0, 0.85, 1],
            ),
          ),
        ),
        Positioned(
          left: wide ? box.maxWidth * 0.26 : 0,
          right: 0,
          top: 0,
          // En ancho, la imagen asoma un poco detrás de los pósteres.
          bottom: wide ? rowHeight - stripHeight * 0.3 : rowHeight,
          child: _backdrop(bg, wide: wide),
        ),
        Positioned(
          left: side,
          top: 0,
          bottom: rowHeight + (wide ? 14 * s : 10),
          width: wide ? math.max(340.0, box.maxWidth * 0.42) : box.maxWidth - side - 20,
          child: _info(context, s: s, wide: wide),
        ),
        if (wide && items.length > 1)
          Positioned(right: 40 * s, bottom: rowHeight + 10 * s, child: _dots(math.max(8, 9 * s))),
        Positioned(
          left: 0,
          right: 0,
          bottom: bottomInset,
          height: headerHeight + stripHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: headerHeight,
                child: Padding(
                  padding: EdgeInsets.only(left: side),
                  child: Text(
                    FluxerStrings.of(context).featured,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: header,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: AppColorScheme.onBackground,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: FluxerPosterStrip(
                  items: items,
                  index: index,
                  width: poster,
                  gap: gap,
                  side: side,
                  focused: focused && spot == FluxerSliderSpot.posters,
                  onOpen: onOpen,
                  onSelect: onSelect,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _info(BuildContext context, {required double s, required bool wide}) {
    final item = _item;
    final strings = FluxerStrings.of(context);
    final text = wide ? math.max(12.5, 16 * s) : 14.5;
    final soft = AppColorScheme.onBackground.withValues(alpha: 0.8);
    final meta = TextStyle(fontSize: text * 0.95, height: 1.2, fontWeight: FontWeight.w600, color: soft);
    final runtime = item.itemType == 'Series' ? null : item.runtime;
    final rating = item.communityRating;
    final overview = item.overview ?? '';
    final details = [
      if (item.year != null) '${item.year}',
      if (runtime != null && runtime.inMinutes > 0) _runtime(runtime),
      if (item.officialRating?.isNotEmpty ?? false) item.officialRating!,
      ...item.genres.take(2),
    ].join('  ·  ');
    final title = Text(
      item.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: wide ? 34 * s : 28,
        height: 1.1,
        fontWeight: FontWeight.w800,
        color: AppColorScheme.onBackground,
      ),
    );
    final logo = item.logoUrl ?? '';
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: wide ? 92 * s : 84, maxWidth: wide ? 360 * s : 260),
          child: logo.isEmpty
              ? title
              : OfflineAwareImage(
                  key: ValueKey(logo),
                  imageUrl: logo,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomLeft,
                  errorWidget: (_, _, _) => title,
                ),
        ),
        SizedBox(height: text * 0.7),
        Row(
          spacing: text * 0.7,
          children: [
            if (rating != null && rating > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(Icons.star_rounded, size: text * 1.25, color: AppColorScheme.accent),
                  Text(rating.toStringAsFixed(1), style: meta),
                ],
              ),
            if (details.isNotEmpty)
              Flexible(child: Text(details, maxLines: 1, overflow: TextOverflow.ellipsis, style: meta)),
          ],
        ),
        if (overview.isNotEmpty) ...[
          SizedBox(height: text * 0.5),
          Text(
            overview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: text, height: 1.35, color: soft),
          ),
        ],
        SizedBox(height: text * 0.9),
        Row(
          spacing: text * 0.75,
          children: [
            if (!item.isExternal)
              Flexible(
                child: _Button(
                  icon: Icons.play_arrow_rounded,
                  label: strings.watchNow,
                  size: text,
                  primary: true,
                  focused: focused && spot == FluxerSliderSpot.play,
                  onTap: onPlay == null ? null : () => onPlay!(item),
                ),
              ),
            Flexible(
              child: _Button(
                icon: Icons.info_outline_rounded,
                label: strings.moreInfo,
                size: text,
                focused: focused && spot == FluxerSliderSpot.info,
                onTap: onOpen == null ? null : () => onOpen!(item),
              ),
            ),
          ],
        ),
        if (!wide && items.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(child: _dots(8)),
          ),
      ],
    );
  }

  static String _runtime(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    return hours > 0 ? '$hours h $minutes min' : '$minutes min';
  }

  Widget _backdrop(Color bg, {required bool wide}) {
    final urls = backdrops.isEmpty ? [_item.backdropUrl ?? ''] : backdrops;
    final clear = bg.withValues(alpha: 0);
    Widget fade(Alignment from, Alignment to, List<Color> colors, List<double> stops) => Positioned(
          // Un poco más grande que la imagen, para que no se vea su borde.
          left: -1,
          right: 0,
          top: 0,
          bottom: -1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: from, end: to, colors: colors, stops: stops),
            ),
          ),
        );
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        ColoredBox(color: bg),
        for (final url in urls)
          if (url.isEmpty)
            ColoredBox(key: const ValueKey(''), color: bg)
          else
            BoundedNetworkImage(
              key: ValueKey(url),
              imageUrl: url,
              alignment: Alignment.topCenter,
              minWidth: 640,
              maxWidth: 1280,
              fadeInDuration: const Duration(milliseconds: 400),
              errorBuilder: (_, _, _) => ColoredBox(color: bg),
            ),
        // Que se lea el menú de arriba.
        fade(
          Alignment.topCenter,
          Alignment.bottomCenter,
          [bg.withValues(alpha: 0.55), clear],
          const [0, 0.22],
        ),
        fade(
          Alignment.bottomCenter,
          Alignment.topCenter,
          [bg, bg.withValues(alpha: wide ? 0.5 : 0.85), clear],
          wide ? const [0, 0.18, 0.42] : const [0, 0.35, 0.75],
        ),
        if (wide)
          fade(
            Alignment.centerLeft,
            Alignment.centerRight,
            [bg, bg.withValues(alpha: 0.6), clear],
            const [0, 0.22, 0.5],
          ),
      ],
    );
  }

  /// Los puntos: siete como mucho, alrededor de la elegida.
  Widget _dots(double size) {
    final shown = math.min(items.length, 7);
    final first = (index - shown ~/ 2).clamp(0, items.length - shown);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = first; i < first + shown; i++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onSelect == null ? null : () => onSelect!(i),
            child: MouseRegion(
              cursor: onSelect == null ? MouseCursor.defer : SystemMouseCursors.click,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: size * 0.4, vertical: size * 0.6),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: i == index ? size * 2.4 : size,
                  height: size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(size),
                    color: i == index
                        ? AppColorScheme.accent
                        : AppColorScheme.onBackground.withValues(alpha: 0.4),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// El marco y el brillo de lo enfocado, los del tema.
BoxDecoration _ring(BorderRadius radius, {required bool selected, required bool focused}) => BoxDecoration(
      borderRadius: radius,
      border: selected
          ? Border.all(color: AppColorScheme.accent.withValues(alpha: focused ? 1 : 0.6), width: 3)
          : null,
      boxShadow: focused
          ? [BoxShadow(color: AppColorScheme.accent.withValues(alpha: 0.5), blurRadius: 14, spreadRadius: 1)]
          : null,
    );

class _Button extends StatelessWidget {
  const _Button({
    required this.icon,
    required this.label,
    required this.size,
    required this.focused,
    this.primary = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final double size;
  final bool primary;
  final bool focused;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AppColorScheme.onAccent : AppColorScheme.onButtonNormal;
    final radius = BorderRadius.circular(size * 0.5);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedScale(
            scale: focused ? 1.06 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: size * 1.1, vertical: size * 0.65),
              decoration: BoxDecoration(
                color: primary ? AppColorScheme.accent : AppColorScheme.buttonNormal.withValues(alpha: 0.8),
                borderRadius: radius,
                border: Border.all(
                  color: focused ? AppColorScheme.onBackground : AppColorScheme.onBackground.withValues(alpha: primary ? 0 : 0.25),
                  width: focused ? 2 : 1,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
                boxShadow: _ring(radius, selected: false, focused: focused).boxShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: size * 0.45,
                children: [
                  Icon(icon, size: size * 1.4, color: fg),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: size, height: 1.2, fontWeight: FontWeight.w700, color: fg),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Los pósteres; la elegida siempre queda a la vista.
class FluxerPosterStrip extends StatefulWidget {
  const FluxerPosterStrip({
    super.key,
    required this.items,
    required this.index,
    required this.width,
    required this.gap,
    required this.side,
    required this.focused,
    this.onOpen,
    this.onSelect,
  });

  final List<MediaBarSlideItem> items;
  final int index;
  final double width;
  final double gap;
  final double side;
  final bool focused;
  final ValueChanged<MediaBarSlideItem>? onOpen;
  final ValueChanged<int>? onSelect;

  @override
  State<FluxerPosterStrip> createState() => _FluxerPosterStripState();
}

class _FluxerPosterStripState extends State<FluxerPosterStrip> {
  final _scroll = ScrollController();
  // La que tiene el ratón encima; pasado un momento se elige, como con el mando.
  int? _hover;
  Timer? _hoverSelect;

  @override
  void didUpdateWidget(FluxerPosterStrip old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index || old.width != widget.width) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.index > 0) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  void dispose() {
    _hoverSelect?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _hoverEnter(int i) {
    setState(() => _hover = i);
    _hoverSelect?.cancel();
    if (i == widget.index || widget.onSelect == null) return;
    _hoverSelect = Timer(const Duration(milliseconds: 200), () {
      if (mounted && _hover == i) widget.onSelect!(i);
    });
  }

  void _hoverExit(int i) {
    if (_hover != i) return;
    _hoverSelect?.cancel();
    setState(() => _hover = null);
  }

  void _reveal() {
    // Con el ratón encima la tira no se mueve: si no, quedaría encima de otra.
    if (!mounted || !_scroll.hasClients || _hover != null) return;
    // La anterior también se ve.
    final target = ((widget.index - 1) * (widget.width + widget.gap)).clamp(0.0, _scroll.position.maxScrollExtent);
    if ((target - _scroll.offset).abs() < 1) return;
    _scroll.animateTo(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
        controller: _scroll,
        primary: false,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.fromLTRB(widget.side, widget.gap, widget.side, widget.gap),
        itemExtent: widget.width + widget.gap,
        itemCount: widget.items.length,
        itemBuilder: (context, i) => Padding(
          padding: EdgeInsets.only(right: widget.gap),
          child: _poster(context, i),
        ),
      );

  Widget _poster(BuildContext context, int i) {
    final item = widget.items[i];
    final selected = i == widget.index;
    final radius = ThemeRegistry.active.borders.cardRadius;
    final url = item.posterUrl ?? '';
    final name = Container(
      color: AppColorScheme.surfaceVariant,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Text(
        item.title,
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: AppColorScheme.onSurface, fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
    // Pulsar una la enseña arriba; pulsar la que ya está, abre su ficha.
    final onTap = selected
        ? (widget.onOpen == null ? null : () => widget.onOpen!(item))
        : (widget.onSelect == null ? null : () => widget.onSelect!(i));
    // Un solo foco: con el ratón en uso, el del ratón; si no, el del mando.
    final pointer = InputModeTracker.pointerIsLive(context);
    final hovered = pointer && _hover == i;
    final lit = hovered || (!pointer && selected && widget.focused);
    return Semantics(
      button: true,
      selected: selected,
      label: item.title,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => _hoverEnter(i),
        onExit: (_) => _hoverExit(i),
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedScale(
            scale: lit ? 1.05 : 1,
            duration: const Duration(milliseconds: 150),
            child: DecoratedBox(
              decoration: _ring(radius, selected: false, focused: lit),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: _ring(radius, selected: selected || hovered, focused: widget.focused || hovered).copyWith(boxShadow: const []),
                child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [ClipRRect(
                  borderRadius: radius,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (url.isEmpty)
                        name
                      else
                        OfflineAwareImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, _, _) => name),
                      if (FluxerPosterInfo.enabled)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: FluxerPosterBand.heightFor(widget.width),
                          child: FluxerPosterBand(itemId: item.itemId, itemType: item.itemType),
                        ),
                    ],
                  ),
                ), FluxerCardPieces.over(FluxerCardPieces.seed(item.itemId, i))]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
