// FluxerPlayer: la pantalla de carga. Un dibujo a pantalla completa (una aurora
// sobre un lago) y encima el logo, en qué va, lo que se va cargando, la barra
// con la cuenta atrás y el Hub y los servidores con su estado.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../hub/fluxer_server_startup_list.dart';
import '../theme/fluxer_decoration.dart';
import '../update/fluxer_startup_update.dart';

class FluxerStartupScene extends StatefulWidget {
  const FluxerStartupScene({super.key, required this.fade});

  /// Con lo que aparece todo al abrir.
  final Animation<double> fade;

  @override
  State<FluxerStartupScene> createState() => _FluxerStartupSceneState();
}

class _FluxerStartupSceneState extends State<FluxerStartupScene> {
  static const _asset = AssetImage('assets/fluxer/startup/aurora.jpg');
  static const _ratio = 1920 / 1080;
  static const _sky = Color(0xFF030818);

  ImageProvider? _image;

  @override
  void dispose() {
    // No se vuelve a ver hasta el próximo arranque: que no ocupe memoria.
    _image?.evict();
    super.dispose();
  }

  /// El dibujo, descodificado al tamaño que ocupa y nunca más grande que él.
  ImageProvider _imageFor(Size size, double dpr) =>
      _image ??= ResizeImage(_asset, width: (math.max(size.width, size.height * _ratio) * dpr).ceil().clamp(1, 1920));

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: _sky,
        child: LayoutBuilder(builder: (context, constraints) {
          final size = constraints.biggest;
          final wide = size.width > size.height;
          return Stack(
            fit: StackFit.expand,
            children: [
              Image(
                image: _imageFor(size, MediaQuery.devicePixelRatioOf(context)),
                fit: BoxFit.cover,
                // Que la cabaña no se corte: en vertical solo cabe ese trozo.
                alignment: wide ? const Alignment(1, 0.6) : const Alignment(0.8, 0),
                opacity: widget.fade,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              // Oscurece donde va el texto.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.5, 0.75, 1],
                    colors: [
                      _sky.withValues(alpha: wide ? 0 : 0.75),
                      _sky.withValues(alpha: wide ? 0 : 0.35),
                      _sky.withValues(alpha: 0),
                      _sky.withValues(alpha: 0.7),
                    ],
                  ),
                ),
              ),
              SafeArea(
                child: FadeTransition(opacity: widget.fade, child: wide ? _wide(size) : _tall()),
              ),
            ],
          );
        }),
      );

  /// La imagen del logo trae margen: así empieza donde el texto de debajo.
  Widget _logo(double height) =>
      Transform.translate(offset: Offset(-0.22 * height, 0), child: FluxerThemeLogo(height: height));

  /// Tele, ordenador y móvil tumbado: todo a la izquierda, con el dibujo libre.
  Widget _wide(Size size) {
    final k = math.min(size.width / 960, size.height / 540).clamp(0.8, 1.6);
    final width = math.min(500 * k, size.width * 0.55);
    return Padding(
      padding: EdgeInsets.fromLTRB(55 * k, math.min(50 * k, size.height * 0.06), 0, math.min(31 * k, size.height * 0.05)),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _logo(80 * k),
              SizedBox(height: 14 * k),
              FluxerStartupUpdateStatus(size: 22 * k),
              SizedBox(height: 14 * k),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: FluxerStartupLogView(scale: k)),
                  const FluxerStartupSkipButton(),
                ],
              ),
              const Spacer(),
              FluxerStartupCountdown(scale: k),
              SizedBox(height: 14 * k),
              FluxerStartupConnections(scale: k),
            ],
          ),
        ),
      ),
    );
  }

  /// Móvil en vertical: el texto arriba, y la cabaña debajo.
  Widget _tall() => Padding(
        padding: const EdgeInsets.fromLTRB(24, 48, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _logo(72),
            const SizedBox(height: 14),
            const FluxerStartupUpdateStatus(size: 20),
            const SizedBox(height: 16),
            const FluxerStartupCountdown(),
            const SizedBox(height: 16),
            const FluxerStartupLogView(),
            const SizedBox(height: 16),
            const FluxerStartupSkipButton(),
            const Spacer(),
            const FluxerStartupConnections(),
          ],
        ),
      );
}
