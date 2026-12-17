// FluxerPlayer: la imagen de un logro.

import 'package:flutter/material.dart';

import '../../ui/widgets/offline_aware_image.dart';
import 'fluxer_rewards_screen.dart' show fluxerRarityColor;

/// La imagen de un logro, sin las esquinas: el mismo recorte que en el Hub
/// (AchievementBadge.vue), que deja sitio al aro de la rareza.
class FluxerAchievementImage extends StatelessWidget {
  const FluxerAchievementImage(this.url, {super.key, required this.fallback});

  final String url;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => ClipOval(
        clipper: const _InnerCircle(),
        child: OfflineAwareImage(imageUrl: url, fit: BoxFit.contain, errorWidget: (_, _, _) => fallback),
      );
}

/// Una medalla que alguien lleva puesta, con el marco de su rareza.
class FluxerMedal extends StatelessWidget {
  const FluxerMedal({super.key, required this.rarity, required this.imageUrl, required this.frameUrl, required this.size});

  final String? rarity;
  final String? imageUrl;
  final String? frameUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trophy = Center(child: Icon(Icons.emoji_events_rounded, size: size * 0.75, color: fluxerRarityColor(rarity)));
    return SizedBox.square(
      dimension: size,
      child: imageUrl == null
          ? trophy
          : Stack(
              fit: StackFit.expand,
              children: [
                FluxerAchievementImage(imageUrl!, fallback: trophy),
                if (frameUrl != null) OfflineAwareImage(imageUrl: frameUrl!, fit: BoxFit.contain, errorWidget: (_, _, _) => const SizedBox.shrink()),
              ],
            ),
    );
  }
}

class _InnerCircle extends CustomClipper<Rect> {
  const _InnerCircle();

  @override
  Rect getClip(Size size) => Rect.fromCircle(center: size.center(Offset.zero), radius: size.shortestSide * 0.41);

  @override
  bool shouldReclip(_InnerCircle oldClipper) => false;
}
