// FluxerPlayer: piezas de las pantallas de pósters con imagen arriba
// («Temáticas», «Universos» y la de una plataforma). El foco lo lleva cada pantalla.

import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../preference/preference_constants.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/media_card.dart';
import '../posters/fluxer_poster_info.dart';

/// Una fila que se desliza; lo elegido siempre queda a la vista.
class FluxerStrip extends StatefulWidget {
  const FluxerStrip({
    super.key,
    required this.count,
    required this.index,
    required this.side,
    required this.gap,
    this.vertical = 0,
    this.top,
    this.follow = true,
    required this.builder,
  });

  final int count;
  final int index;
  final double side;
  final double gap;
  final double vertical;

  /// Hueco de arriba, si no es [vertical].
  final double? top;

  /// Falso si se ha elegido con el ratón: la fila no se mueve, que lo de debajo
  /// sería otra cosa.
  final bool follow;
  final Widget Function(int index) builder;

  @override
  State<FluxerStrip> createState() => _FluxerStripState();
}

class _FluxerStripState extends State<FluxerStrip> {
  late var _keys = _makeKeys();

  List<GlobalKey> _makeKeys() => [for (var i = 0; i < widget.count; i++) GlobalKey()];

  @override
  void didUpdateWidget(FluxerStrip old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count) _keys = _makeKeys();
    if (old.index != widget.index && widget.follow) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _reveal() {
    final context = mounted ? _keys[widget.index].currentContext : null;
    final box = context?.findRenderObject();
    if (context == null || box == null) return;
    // Solo esta fila: la pantalla no se mueve.
    Scrollable.of(context).position.ensureVisible(
      box,
      alignment: 0.5,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          scrollbars: false,
          dragDevices: PointerDeviceKind.values.toSet(),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: EdgeInsets.fromLTRB(widget.side, widget.top ?? widget.vertical, widget.side, widget.vertical),
          child: Row(
            crossAxisAlignment: widget.top == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            spacing: widget.gap,
            children: [
              for (var i = 0; i < widget.count; i++) KeyedSubtree(key: _keys[i], child: widget.builder(i)),
            ],
          ),
        ),
      );
}

/// Algo que se pulsa; el foco lo lleva la pantalla.
class FluxerTappable extends StatelessWidget {
  const FluxerTappable({
    super.key,
    required this.label,
    required this.selected,
    required this.focused,
    required this.onTap,
    this.onHover,
    this.onMenu,
    required this.child,
  });

  final String label;
  final bool selected;
  final bool focused;
  final VoidCallback onTap;

  /// Al pasar el ratón por encima: la pantalla lo elige igual que con el mando.
  final VoidCallback? onHover;

  /// Botón derecho o dejar pulsado.
  final VoidCallback? onMenu;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          // onHover y no onEnter: solo si se mueve el ratón, no si la lista se
          // desplaza con el teclado por debajo de él.
          onHover: onHover == null ? null : (_) => onHover!(),
          child: GestureDetector(
            onTap: onTap,
            onLongPress: onMenu,
            onSecondaryTap: onMenu,
            child: AnimatedScale(
              scale: focused ? 1.06 : 1,
              duration: const Duration(milliseconds: 150),
              child: child,
            ),
          ),
        ),
      );
}

/// Lo que se enciende con el ratón encima, sin elegirse hasta que se pulsa.
class FluxerHoverLight extends StatefulWidget {
  const FluxerHoverLight({super.key, required this.onChange, required this.builder});

  final ValueChanged<bool> onChange;
  final Widget Function(bool hovered) builder;

  @override
  State<FluxerHoverLight> createState() => _FluxerHoverLightState();
}

class _FluxerHoverLightState extends State<FluxerHoverLight> {
  bool _hovered = false;

  void _set(bool hovered) {
    if (hovered == _hovered || !mounted) return;
    setState(() => _hovered = hovered);
    widget.onChange(hovered);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        opaque: false,
        onHover: (_) => _set(true),
        onExit: (_) => _set(false),
        child: widget.builder(_hovered),
      );
}

/// El brillo de lo enfocado.
List<BoxShadow>? fluxerGlow(bool focused) => focused
    ? [BoxShadow(color: AppColorScheme.accent.withValues(alpha: 0.5), blurRadius: 14, spreadRadius: 1)]
    : null;

/// La imagen grande de arriba, a la derecha y fundida con el fondo.
class FluxerHeroImage extends StatelessWidget {
  const FluxerHeroImage({super.key, required this.url, required this.wide});

  final String? url;
  final bool wide;

  static Widget _fade(Alignment from, Alignment to, List<Color> colors, List<double> stops) => Positioned(
        // Un poco más grande que la imagen, para que no se vea su borde.
        left: -1,
        right: 0,
        top: 0,
        bottom: -1,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: LinearGradient(begin: from, end: to, colors: colors, stops: stops)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bg = AppColorScheme.background;
    final clear = bg.withValues(alpha: 0);
    final url = this.url;
    return Positioned.fill(
      left: wide ? MediaQuery.sizeOf(context).width * 0.34 : 0,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: url == null
                ? ColoredBox(key: const ValueKey(''), color: bg)
                : BoundedNetworkImage(
                    key: ValueKey(url),
                    imageUrl: url,
                    alignment: const Alignment(0, -0.4),
                    minWidth: 640,
                    maxWidth: 1280,
                    errorBuilder: (_, _, _) => ColoredBox(color: bg),
                  ),
          ),
          _fade(Alignment.topCenter, Alignment.bottomCenter, [bg.withValues(alpha: 0.5), clear], const [0, 0.3]),
          _fade(
            Alignment.bottomCenter,
            Alignment.topCenter,
            [bg, bg.withValues(alpha: wide ? 0.45 : 0.75), clear],
            wide ? const [0, 0.25, 0.6] : const [0, 0.4, 0.85],
          ),
          if (wide)
            _fade(
              Alignment.centerLeft,
              Alignment.centerRight,
              [bg, bg.withValues(alpha: 0.6), clear],
              const [0, 0.25, 0.6],
            ),
        ],
      ),
    );
  }
}

/// Las medidas de una cuadrícula de pósters a lo ancho de [of].room.
class FluxerPosterGrid {
  const FluxerPosterGrid._(this.columns, this.spacing, this.cardWidth, this.cardHeight, this.headroom, this.imageWidth);

  static const aspect = 2 / 3;

  factory FluxerPosterGrid.of(
    BuildContext context, {
    required double room,
    required double posterWidth,
    required double minSpacing,
    required bool expansion,
  }) {
    final spacing = MediaCard.focusGap(posterWidth, minimum: minSpacing);
    final columns = ((room + spacing) / (posterWidth + spacing)).floor().clamp(3, 1000);
    final cardWidth = (room - spacing * (columns - 1)) / columns;
    // La banda bajo el póster hace la tarjeta más alta: la fila la reserva.
    final cardHeight = MediaCard.layoutHeight(context, width: cardWidth, aspectRatio: aspect, hasSubtitle: true) +
        (FluxerPosterInfo.enabled ? FluxerPosterBand.heightForImage(cardWidth / aspect) : 0.0);
    return FluxerPosterGrid._(
      columns,
      spacing,
      cardWidth,
      cardHeight,
      MediaCard.focusHeadroom(cardWidth / aspect, expansion: expansion) + MediaCard.focusRingOutset,
      (cardWidth * MediaQuery.devicePixelRatioOf(context)).round().clamp(200, 1400),
    );
  }

  final int columns;
  final double spacing;
  final double cardWidth;
  final double cardHeight;

  /// Lo que crece hacia arriba la tarjeta enfocada.
  final double headroom;
  final int imageWidth;

  double get rowExtent => cardHeight + spacing + headroom;

  SliverGridDelegate get delegate => SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: spacing,
        mainAxisSpacing: spacing + headroom,
        childAspectRatio: cardWidth / cardHeight,
      );
}

/// El póster de un título, con su nombre y su año.
class FluxerTitleCard extends StatelessWidget {
  const FluxerTitleCard({
    super.key,
    required this.item,
    required this.width,
    required this.imageUrl,
    required this.focused,
    required this.expansion,
    required this.watchedBehavior,
    required this.onMenu,
    required this.onTap,
    required this.onHover,
  });

  final AggregatedItem item;
  final double width;
  final String? imageUrl;
  final bool focused;
  final bool expansion;
  final WatchedIndicatorBehavior watchedBehavior;
  final VoidCallback onMenu;
  final VoidCallback onTap;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context) => MouseRegion(
        opaque: false,
        onHover: (_) => onHover(),
        child: _card(),
      );

  Widget _card() => MediaCard(
        key: ValueKey('${item.serverId}|${item.id}'),
        title: item.name,
        playItem: item,
        subtitle: item.productionYear?.toString(),
        imageUrl: imageUrl,
        width: width,
        aspectRatio: FluxerPosterGrid.aspect,
        itemType: item.type,
        isPlayed: item.isPlayed,
        isFavorite: item.isFavorite,
        unplayedCount: item.unplayedItemCount,
        playedPercentage: item.playedPercentage,
        watchedBehavior: watchedBehavior,
        posterBadgeItemId: item.id,
        fluxerInfoItemId: FluxerPosterInfo.enabled ? item.id : null,
        cardFocusExpansion: expansion,
        externalIsFocused: focused,
        onLongPress: onMenu,
        onTap: onTap,
      );
}

/// El hueco de un póster mientras se carga.
class FluxerTitlePlaceholder extends StatelessWidget {
  const FluxerTitlePlaceholder({super.key});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: AspectRatio(
          aspectRatio: FluxerPosterGrid.aspect,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColorScheme.onBackground.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
}

/// Una pestaña, con su raya debajo.
class FluxerPageTab extends StatelessWidget {
  const FluxerPageTab({
    super.key,
    required this.label,
    required this.height,
    required this.selected,
    required this.focused,
    required this.onTap,
    this.onHover,
  });

  final String label;
  final double height;
  final bool selected;
  final bool focused;
  final VoidCallback onTap;
  final VoidCallback? onHover;

  @override
  Widget build(BuildContext context) => FluxerTappable(
        label: label,
        selected: selected,
        focused: focused,
        onTap: onTap,
        onHover: onHover,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 3,
                color: focused
                    ? AppColorScheme.onBackground
                    : selected
                    ? AppColorScheme.accent
                    : Colors.transparent,
              ),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: height * 0.42,
              height: 1.2,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: AppColorScheme.onBackground.withValues(alpha: selected || focused ? 1 : 0.7),
            ),
          ),
        ),
      );
}

/// Un botón de filtro: con [active], hay algo elegido.
class FluxerPageFilter extends StatelessWidget {
  const FluxerPageFilter({
    super.key,
    required this.label,
    required this.icon,
    required this.height,
    required this.active,
    required this.focused,
    required this.onTap,
    this.onHover,
    this.semantics,
  });

  final String? label;
  final String? semantics;
  final IconData icon;
  final double height;
  final bool active;
  final bool focused;
  final VoidCallback onTap;
  final VoidCallback? onHover;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColorScheme.onAccent : AppColorScheme.onButtonNormal;
    return FluxerTappable(
      label: semantics ?? label ?? '',
      selected: active,
      focused: focused,
      onTap: onTap,
      onHover: onHover,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: height * 0.3),
        decoration: BoxDecoration(
          color: active ? AppColorScheme.accent : AppColorScheme.buttonNormal.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(height * 0.28),
          border: Border.all(
            color: AppColorScheme.onBackground.withValues(alpha: focused ? 1 : (active ? 0 : 0.2)),
            width: focused ? 2 : 1,
          ),
          boxShadow: fluxerGlow(focused),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: height * 0.1,
          children: [
            if (label != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: height * 4),
                child: Text(
                  label!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: height * 0.36, height: 1.2, fontWeight: FontWeight.w600, color: fg),
                ),
              ),
            Icon(icon, size: height * 0.52, color: fg),
          ],
        ),
      ),
    );
  }
}
