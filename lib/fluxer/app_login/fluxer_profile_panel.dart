import 'package:flutter/material.dart';

import 'package:moonfin_design/moonfin_design.dart';
import '../theme/fluxer_decoration.dart';

/// Fondo azul oscuro de las pantallas de perfiles en el móvil.
const fluxerSheetColor = Color(0xFF0A1324);

/// Cabecera del móvil: logo, título con icono y una línea debajo.
class FluxerSheetHeader extends StatelessWidget {
  const FluxerSheetHeader({super.key, required this.title, required this.subtitle, this.trailing});

  final String title;
  final String subtitle;

  /// El botón de cerrar, a la derecha del logo.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final onSurface = AppColorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const FluxerThemeLogo(height: 34),
              if (trailing != null) Align(alignment: Alignment.centerRight, child: trailing),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.group_outlined, size: 24, color: onSurface),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: onSurface),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: onSurface.withValues(alpha: 0.6)),
        ),
      ],
    );
  }
}

/// La foto grande asomando por encima de una tarjeta azul con la
/// suscripción dentro.
class FluxerProfilePanel extends StatelessWidget {
  const FluxerProfilePanel({super.key, required this.hero, this.card});

  final Widget hero;
  final Widget? card;

  /// La tarjeta empieza a media foto (la foto mide 120).
  static const _cardTop = 60.0;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Stack(
      children: [
        Positioned.fill(
          top: _cardTop,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: accent.withValues(alpha: 0.28)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFF1C4F9A).withValues(alpha: 0.75),
                  const Color(0xFF0E1A33),
                  const Color(0xFF0B1427),
                ],
                stops: const [0, 0.45, 1],
              ),
              boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.10), blurRadius: 30)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: CustomPaint(painter: _WavePainter(accent)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              hero,
              if (card != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: card),
            ],
          ),
        ),
      ],
    );
  }
}

/// Dos estelas de luz que cruzan la tarjeta a la altura de la foto.
class _WavePainter extends CustomPainter {
  _WavePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    void wave(double y0, double y1, double alpha, double width) {
      final path = Path()
        ..moveTo(0, y0)
        ..cubicTo(size.width * 0.3, y0 - 40, size.width * 0.6, y1 + 50, size.width, y1);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color.withValues(alpha: alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }

    wave(110, 30, 0.35, 10);
    wave(130, 60, 0.18, 22);
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color;
}
