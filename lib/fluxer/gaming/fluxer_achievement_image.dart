// FluxerPlayer: la imagen de un logro.

import 'package:flutter/material.dart';

import '../../ui/widgets/offline_aware_image.dart';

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

class _InnerCircle extends CustomClipper<Rect> {
  const _InnerCircle();

  @override
  Rect getClip(Size size) => Rect.fromCircle(center: size.center(Offset.zero), radius: size.shortestSide * 0.41);

  @override
  bool shouldReclip(_InnerCircle oldClipper) => false;
}
