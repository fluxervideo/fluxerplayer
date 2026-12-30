// FluxerPlayer: piezas de los universos que enseñan cada película al lado de
// la que copia: sus colores, el póster, la etiqueta de los días y su cartel en
// la lista de universos.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/aggregated_item.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_poster_page.dart';
import 'fluxer_universes.dart';

/// Los suyos, en cualquier tema.
const fluxerDuelYellow = Color(0xFFFFD21A);
const fluxerDuelBlack = Color(0xFF0D0C0B);
const fluxerDuelRed = Color(0xFFE4261C);

const fluxerDuelFont = 'BowlbyOne';
const fluxerDuelNarrow = 'ArchivoNarrow';

class FluxerDuelPoster extends StatelessWidget {
  const FluxerDuelPoster({super.key, required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const empty = ColoredBox(color: Color(0xFF35302C));
    return switch (url) {
      final url? => BoundedNetworkImage(imageUrl: url, minWidth: 160, maxWidth: 500, errorBuilder: (_, _, _) => empty),
      null => empty,
    };
  }
}

/// «44 días después», en rojo y torcida.
class FluxerDuelDays extends StatelessWidget {
  const FluxerDuelDays({super.key, required this.days, required this.size});

  final int days;
  final double size;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: -9 * math.pi / 180,
        child: Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.1),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: fluxerDuelRed,
            boxShadow: [BoxShadow(color: Color(0x88000000), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (days != 0)
                  Text('${days.abs()}', style: TextStyle(fontFamily: fluxerDuelFont, fontSize: size * 0.32, height: 1, color: Colors.white)),
                Text(
                  FluxerStrings.of(context).universeDays(days),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: size * 0.135, height: 1.1, fontWeight: FontWeight.w700, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      );
}

/// El cartel de la lista de universos: a todo lo ancho, con sus carátulas
/// asomando; con el mando o el ratón encima, suben.
class FluxerDuelBanner extends StatelessWidget {
  const FluxerDuelBanner({
    super.key,
    required this.universe,
    required this.titles,
    required this.posterOf,
    required this.focused,
    required this.onHover,
    required this.onTap,
  });

  final FluxerUniverse universe;

  /// Null mientras llegan.
  final FluxerUniverseTitles? titles;
  final String? Function(AggregatedItem item, int maxWidth) posterOf;
  final bool focused;
  final VoidCallback onHover;
  final VoidCallback onTap;

  static double heightFor(double width) => width < 700 ? 250 : (width * 0.24).clamp(170.0, 460.0);

  List<String> _posters() {
    final titles = this.titles;
    if (titles == null) return const [];
    final items = [for (final group in titles.duelGroups(universe)) ...group.duels.map((duel) => duel.copy)];
    // Una de las que no copian a nadie, en medio.
    if (titles.alone(universe).lastOrNull case final item?) items.insert(math.min(2, items.length), item);
    return items.map((item) => posterOf(item, 400)).nonNulls.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return FluxerTappable(
      label: '${universe.name}. ${universe.description}',
      selected: false,
      focused: false,
      onTap: onTap,
      onHover: onHover,
      child: AnimatedScale(
        scale: focused ? 1.012 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          decoration: BoxDecoration(color: fluxerDuelYellow, borderRadius: radius, boxShadow: fluxerGlow(focused)),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: focused ? Border.all(color: Colors.white, width: 4) : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(builder: (context, box) => _inside(box.maxWidth, box.maxHeight)),
        ),
      ),
    );
  }

  Widget _inside(double w, double h) {
    final small = w < 700;
    final posters = _posters();
    final height = small ? 165.0 : h * 0.92;
    final width = height * 2 / 3;
    final from = small ? 0.0 : w * 0.35;
    final last = math.max(1, posters.length - 1);
    final step = math.min(small ? 70.0 : h * 0.53, (w - from - width * (small ? 0.4 : 1)) / last);
    final left = small ? (w - width - step * (posters.length - 1)) / 2 : from;
    final top = small ? 78.0 : 0.0;
    double drop(int i) => switch ((focused, i % 3 == 2, i.isOdd)) {
          (true, _, final odd) => height * (odd ? 0.15 : 0.08),
          (_, true, _) => height * 0.11,
          (_, _, final odd) => height * (odd ? 0.26 : 0.16),
        };
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: small ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            universe.name,
            maxLines: 1,
            style: TextStyle(fontFamily: fluxerDuelFont, fontSize: small ? 36 : w * 0.042, height: 1.1, color: fluxerDuelBlack),
          ),
        ),
        if (universe.description.isNotEmpty) ...[
          SizedBox(height: small ? 4 : h * 0.05),
          Text(
            universe.description,
            maxLines: small ? 1 : 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: small ? 15 : w * 0.0175, height: 1.25, fontWeight: FontWeight.w700, color: fluxerDuelBlack),
          ),
        ],
      ],
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (i, poster) in posters.indexed)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            left: left + step * i,
            top: top + drop(i),
            width: width,
            height: height,
            child: Transform.rotate(
              angle: (i % 3 == 2 ? -2 : (i.isOdd ? 4 : -5)) * math.pi / 180,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: const [BoxShadow(color: Color(0x77000000), blurRadius: 14, offset: Offset(0, 4))],
                ),
                child: ClipRRect(borderRadius: BorderRadius.circular(4), child: FluxerDuelPoster(url: poster)),
              ),
            ),
          ),
        if (small)
          Positioned(left: 16, right: 16, top: 16, child: text)
        else
          Positioned(left: w * 0.035, top: 0, bottom: 0, width: w * 0.29, child: Align(alignment: Alignment.centerLeft, child: text)),
      ],
    );
  }
}
