// FluxerPlayer: estilo «Fluxer» de la barra de inicio: el fondo a toda
// pantalla y, abajo, una franja con los datos de la elegida y los pósteres.
// Aquí, lo que se ve; el mando, el ratón y el paso solo, en
// fluxer_media_bar_widget.dart.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/media_bar_slide_item.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/mediabar/media_bar_nav_arrow.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../theme/fluxer_decoration.dart';

const _band = Color(0xB80E1116);
const _panel = Color(0xFF12161C);
const _soft = Color(0xFFD5D8DD);

class FluxerMediaBarView extends StatelessWidget {
  const FluxerMediaBarView({
    super.key,
    required this.items,
    required this.index,
    this.lastMove = 0,
    this.backdrops = const [],
    this.focused = false,
    this.leftInset = 0,
    this.bottomInset = 0,
    this.onOpen,
    this.onMove,
  });

  final List<MediaBarSlideItem> items;
  final int index;

  /// Cuántas se ha movido la última vez (1 siguiente, -1 anterior).
  final int lastMove;

  /// Los fondos, del que se va al que llega. Vacío: el de la elegida.
  final List<String> backdrops;

  final bool focused;
  final double leftInset;
  final double bottomInset;
  final ValueChanged<MediaBarSlideItem>? onOpen;
  final ValueChanged<int>? onMove;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: LayoutBuilder(
          builder: (context, box) =>
              box.maxWidth >= 700 && box.maxWidth > box.maxHeight * 1.1 ? _wide(context, box) : _tall(context, box),
        ),
      );

  MediaBarSlideItem get _item => items[index];

  // ── Tele, ordenador y móvil tumbado ─────────────────────────────────────────

  Widget _wide(BuildContext context, BoxConstraints box) {
    final s = math.min(box.maxHeight / 720, box.maxWidth / 1180).clamp(0.75, 1.8);
    final bandHeight = 236 * s;
    final panelWidth = leftInset + 540 * s;
    final arrows = PlatformDetection.useDesktopUi && items.length > 1 && onMove != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        _fadeBottom(_backdrop(fadeTop: true)),
        Positioned(
          left: 0,
          right: 0,
          bottom: 48 * s + bottomInset,
          height: bandHeight,
          child: ColoredBox(
            color: _band,
            child: ClipPath(clipper: FluxerPiecesClip(left: panelWidth), child: Stack(
              clipBehavior: Clip.none,
              children: [
                ..._posters(
                  width: 130 * s,
                  step: 148 * s,
                  start: panelWidth + 48 * s,
                  top: 20 * s,
                  barWidth: box.maxWidth,
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: panelWidth,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpen == null ? null : () => onOpen!(_item),
                    child: ClipPath(
                      clipper: _Slant(right: 34 * s),
                      child: ColoredBox(
                        color: _panel,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(leftInset + 40 * s, 18 * s, 66 * s, 18 * s),
                          child: _info(context, label: 17 * s, title: 34 * s, text: 17 * s),
                        ),
                      ),
                    ),
                  ),
                ),
                if (arrows)
                  ...mediaBarNavArrows(
                    context,
                    leftInset: panelWidth - 8,
                    onPrevious: () => onMove!(-1),
                    onNext: () => onMove!(1),
                  ),
              ],
            )),
          ),
        ),
      ],
    );
  }

  // ── Móvil de pie ────────────────────────────────────────────────────────────

  Widget _tall(BuildContext context, BoxConstraints box) {
    const slant = 30.0;
    const poster = 92.0;
    final panelHeight = math.min(360.0, box.maxHeight * 0.68);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: math.max(0, panelHeight - slant + bottomInset),
          child: _backdrop(fadeTop: true),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: panelHeight + bottomInset,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpen == null ? null : () => onOpen!(_item),
            child: ClipPath(
              clipper: const _Slant(top: slant),
              child: ColoredBox(
                color: _panel,
                child: Padding(
                  padding: EdgeInsets.only(bottom: 14 + bottomInset),
                  child: Column(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(leftInset + 20, slant + 6, 20, 12),
                          child: _info(context, label: 14, title: 26, text: 14.5),
                        ),
                      ),
                      SizedBox(
                        height: poster * 1.5 + 8,
                        child: ClipPath(clipper: const FluxerPiecesClip(), child: Stack(
                          clipBehavior: Clip.none,
                          children: _posters(
                            width: poster,
                            step: poster + 12,
                            start: leftInset + 20,
                            top: 4,
                            barWidth: box.maxWidth,
                            // Sin panel al lado que la tape.
                            showPrevious: false,
                          ),
                        )),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Piezas ──────────────────────────────────────────────────────────────────

  Widget _info(BuildContext context, {required double label, required double title, required double text}) {
    final item = _item;
    final runtime = item.itemType == 'Series' ? null : item.runtime;
    final rating = item.communityRating;
    final meta = TextStyle(fontSize: text * 0.95, color: Colors.white, height: 1.2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          FluxerStrings.of(context).featured,
          maxLines: 1,
          style: TextStyle(fontSize: label, fontWeight: FontWeight.w700, color: _soft, height: 1.2),
        ),
        Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: title, fontWeight: FontWeight.w800, color: AppColorScheme.accent, height: 1.25),
        ),
        SizedBox(height: text * 0.3),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // Solo las líneas enteras que caben.
              final line = MediaQuery.textScalerOf(context).scale(text) * 1.35;
              final lines = (box.maxHeight / line).floor().clamp(0, 3);
              final overview = item.overview;
              if (lines == 0 || overview == null || overview.isEmpty) return const SizedBox.shrink();
              return Text(
                overview,
                maxLines: lines,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: text, color: _soft, height: 1.35),
              );
            },
          ),
        ),
        SizedBox(height: text * 0.4),
        Row(
          spacing: text,
          children: [
            if (item.year != null) Text('${item.year}', style: meta),
            if (rating != null && rating > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(Icons.star_rounded, size: text * 1.2, color: AppColorScheme.accent),
                  Text(rating.toStringAsFixed(1), style: meta),
                ],
              ),
            if (runtime != null && runtime.inMinutes > 0)
              Flexible(child: Text(_runtime(runtime), maxLines: 1, overflow: TextOverflow.ellipsis, style: meta)),
          ],
        ),
      ],
    );
  }

  static String _runtime(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    return hours > 0 ? '$hours h $minutes min' : '$minutes min';
  }

  Widget _backdrop({bool fadeTop = false}) {
    final urls = backdrops.isEmpty ? [_item.backdropUrl ?? ''] : backdrops;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: AppColorScheme.surface),
        for (final url in urls)
          if (url.isEmpty)
            ColoredBox(key: const ValueKey(''), color: AppColorScheme.surface)
          else
            BoundedNetworkImage(
              key: ValueKey(url),
              imageUrl: url,
              alignment: Alignment.topCenter,
              minWidth: 640,
              maxWidth: 1280,
              fadeInDuration: const Duration(milliseconds: 400),
              errorBuilder: (_, _, _) => ColoredBox(color: AppColorScheme.surface),
            ),
        // Que se lea el menú de arriba.
        if (fadeTop)
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 110,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x8C000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// En el ordenador, el fondo se funde por abajo con las filas.
  Widget _fadeBottom(Widget child) => !PlatformDetection.useDesktopUi
      ? child
      : ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Colors.transparent],
            stops: [0.85, 1],
          ).createShader(bounds),
          child: child,
        );

  /// El sitio de cada póster contando desde la elegida (0); dan la vuelta. Con
  /// bastantes, la anterior asoma por detrás del panel (-1).
  int _place(int i, int selected, bool showPrevious) {
    final n = items.length;
    if (showPrevious && n >= 4) return (i - selected + 1 + n) % n - 1;
    return (i - selected + n) % n;
  }

  List<Widget> _posters({
    required double width,
    required double step,
    required double start,
    required double top,
    required double barWidth,
    bool showPrevious = true,
  }) {
    final n = items.length;
    final last = ((barWidth - start) / step).ceil() + 1;
    return [
      for (var i = 0; i < n; i++)
        if (_place(i, index, showPrevious) case final place when place <= last)
          AnimatedPositioned(
            key: ValueKey('${items[i].serverId}|${items[i].itemId}'),
            // La que da la vuelta cambia de sitio sin cruzar la pantalla.
            duration: place - _place(i, (index - lastMove) % n, showPrevious) == -lastMove
                ? const Duration(milliseconds: 280)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            left: start + place * step,
            top: top,
            width: width,
            height: width * 1.5,
            child: _poster(i, selected: i == index, radius: width * 0.05),
          ),
    ];
  }

  Widget _poster(int i, {required bool selected, required double radius}) {
    final item = items[i];
    final url = item.posterUrl;
    final name = Container(
      color: const Color(0xFF262B36),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Text(
        item.title,
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
    return MouseRegion(
      cursor: onOpen == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onOpen == null ? null : () => onOpen!(item),
        child: Semantics(
          button: true,
          selected: selected,
          label: item.title,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: selected
                  ? Border.all(
                      color: AppColorScheme.accent.withValues(alpha: focused || !PlatformDetection.isTV ? 1 : 0.55),
                      width: 4,
                    )
                  : null,
            ),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: url == null || url.isEmpty
                      ? name
                      : OfflineAwareImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, _, _) => name),
                ),
                FluxerCardPieces.over(FluxerCardPieces.seed(item.itemId, i)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// El corte inclinado del panel: por la derecha o por arriba.
class _Slant extends CustomClipper<Path> {
  const _Slant({this.right = 0, this.top = 0});

  final double right;
  final double top;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, top)
    ..lineTo(size.width, 0)
    ..lineTo(size.width - right, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_Slant old) => old.right != right || old.top != top;
}
