// FluxerPlayer: las filas «Moderna» y «Carrusel» del inicio nuevo: carátulas
// que se abren en apaisado al elegirlas, con los datos debajo o en un panel.

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../data/models/aggregated_item.dart';
import '../../ui/screens/home/home_row_card_image.dart';
import '../../ui/widgets/carousel_panel.dart';
import '../../ui/widgets/modern_row.dart';
import '../../util/platform_detection.dart';
import '../../preference/user_preferences.dart';
import 'fluxer_home_preview.dart';
import 'fluxer_new_home_cards.dart';
import 'fluxer_new_home_metrics.dart';
import 'fluxer_new_home_strip.dart';
import 'package:server_core/server_core.dart' show ImageApi;

class FluxerExpandRow extends StatefulWidget {
  const FluxerExpandRow({
    super.key,
    required this.id,
    required this.metrics,
    required this.title,
    required this.items,
    required this.itemKey,
    required this.expands,
    required this.posterWidth,
    required this.imageHeight,
    required this.height,
    required this.top,
    required this.poster,
    required this.images,
    required this.prefs,
    required this.panel,
    required this.details,
    required this.watching,
    required this.focusColor,
    required this.focusNode,
    required this.onVertical,
    required this.onOpen,
    required this.onMenu,
    required this.onSelected,
    this.preview,
    this.onNearEnd,
  });

  final String id;
  final FluxerHomeMetrics metrics;
  final String title;
  final List<AggregatedItem> items;
  final Object Function(AggregatedItem item) itemKey;

  /// «Ver todo» y lo que ya es apaisado no se abren.
  final bool Function(AggregatedItem item) expands;
  final double Function(AggregatedItem item) posterWidth;
  final double imageHeight;

  /// De la carátula con lo que lleva debajo.
  final double height;
  final double top;
  final Widget Function(AggregatedItem item, int index, bool focused, VoidCallback onTap) poster;
  final ImageApi Function(AggregatedItem item) images;
  final UserPreferences prefs;

  /// Carrusel: los datos, en un panel debajo de la fila.
  final bool panel;
  final bool details;
  final bool watching;
  final Color focusColor;
  final FocusNode focusNode;
  final bool Function(bool isUp) onVertical;
  final void Function(AggregatedItem item) onOpen;
  final void Function(AggregatedItem item) onMenu;
  final void Function(AggregatedItem item) onSelected;
  final FluxerHomePreview? preview;
  final VoidCallback? onNearEnd;

  @override
  State<FluxerExpandRow> createState() => _FluxerExpandRowState();
}

class _FluxerExpandRowState extends State<FluxerExpandRow> {
  /// La abierta con el ratón o el dedo.
  final _open = ValueNotifier<Object?>(null);

  /// La del panel.
  final _shown = ValueNotifier<AggregatedItem?>(null);

  @override
  void dispose() {
    _open.dispose();
    _shown.dispose();
    super.dispose();
  }

  void _select(AggregatedItem item) {
    if (widget.expands(item)) _shown.value = item;
    widget.onSelected(item);
  }

  /// Con el dedo, el primer toque la abre y el segundo entra.
  void _tap(AggregatedItem item) {
    final key = widget.itemKey(item);
    if (PlatformDetection.useMobileUi && widget.expands(item) && _open.value != key) {
      _open.value = key;
      _select(item);
      return;
    }
    widget.onOpen(item);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.metrics;
    final wide = widget.imageHeight * 16 / 9;
    // La nota y tres líneas de resumen.
    final under = widget.details && !widget.panel ? math.max(m.pick(120, 74), 34 + MediaQuery.textScalerOf(context).scale(56)) : 0.0;
    final height = math.max(widget.height, widget.imageHeight + under);
    final strip = FluxerHomeStrip<AggregatedItem>(
      id: widget.id,
      metrics: m,
      title: widget.title,
      top: widget.top,
      items: widget.items,
      itemKey: (item, _) => widget.itemKey(item),
      widthOf: (i) => widget.posterWidth(widget.items[i]),
      height: height,
      focusNode: widget.focusNode,
      onVertical: widget.onVertical,
      onTap: widget.onOpen,
      onLongPress: widget.onMenu,
      onSelected: _select,
      onNearEnd: widget.onNearEnd,
      itemBuilder: (context, item, i, focused) {
        void tap() => _tap(item);
        if (!widget.expands(item)) return Align(alignment: Alignment.topLeft, widthFactor: 1, child: widget.poster(item, i, focused, tap));
        final key = widget.itemKey(item);
        final poster = widget.posterWidth(item);
        return MouseRegion(
          onEnter: (event) {
            if (event.kind != PointerDeviceKind.mouse) return;
            _open.value = key;
            _shown.value = item;
          },
          onExit: (_) {
            if (_open.value == key && !PlatformDetection.useMobileUi) _open.value = null;
          },
          child: ValueListenableBuilder(
            valueListenable: _open,
            builder: (context, open, _) {
              final expanded = open == key || (open == null && focused);
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: expanded ? wide : poster,
                height: height,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 0,
                  maxWidth: expanded ? wide : poster,
                  child: expanded ? _expanded(item, focused, wide, under, tap) : widget.poster(item, i, focused, tap),
                ),
              );
            },
          ),
        );
      },
    );
    if (!widget.panel || !widget.details) return strip;
    final scale = m.wide ? (PlatformDetection.isTV ? 0.8 : m.k * 1.3) : 1.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        strip,
        SizedBox(height: carouselPanelGap(scale)),
        Padding(
          padding: EdgeInsets.only(left: m.left, right: m.right),
          child: SizedBox(
            height: carouselPanelHeight(scale),
            child: ValueListenableBuilder(
              valueListenable: _shown,
              builder: (context, shown, _) {
                final item = widget.items.contains(shown) ? shown! : widget.items.first;
                return GestureDetector(
                  onTap: () => widget.onOpen(item),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: CarouselPanel(
                      key: ValueKey(widget.itemKey(item)),
                      item: item,
                      desktopScale: scale,
                      backdropUrl: carouselBackdropUrl(item, widget.images(item)),
                      ratings: CarouselPanel.homeRatings(item, widget.prefs),
                      showOverview: !widget.prefs.get(UserPreferences.hideHomeMediaDescription),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _expanded(AggregatedItem item, bool focused, double width, double under, VoidCallback tap) {
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FluxerWideCard(
            item: item,
            images: widget.images(item),
            width: width,
            height: widget.imageHeight,
            watching: widget.watching,
            focused: focused,
            focusColor: widget.focusColor,
            onTap: tap,
            onLongPress: () => widget.onMenu(item),
            prefs: widget.prefs,
            row: widget.id,
            preview: widget.preview,
            // Con los datos debajo, la nota va en ellos.
            showRating: !widget.details,
            onHover: () => widget.onSelected(item),
          ),
          if (under > 0)
            SizedBox(
              height: under,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxHeight: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ModernCardDetails(
                      prefs: widget.prefs,
                      ratingSettings: UserPreferences.homeRowsRatings,
                      cardWidth: width,
                      detailsWidth: width,
                      overview: item.overview,
                      communityRating: item.communityRating,
                      criticRating: item.criticRating,
                      personalRating: item.personalRating,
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
