// FluxerPlayer: la versión de la app; en las betas, «v1.9.0» y al lado la
// etiqueta «BETA 5».

import 'package:flutter/material.dart';

import '../../util/app_beta.dart';
import '../fluxer_strings.dart';

final _beta = RegExp(r'^(.+)-beta\.(\d+)$');

bool fluxerIsBeta(String version) => _beta.hasMatch(version);

class FluxerVersionLabel extends StatelessWidget {
  const FluxerVersionLabel({super.key, required this.version, required this.color, this.prefix = '', this.fontSize = 12});

  /// Versión completa (1.9.0 o 1.9.0-beta.5).
  final String version;
  final Color color;
  final String prefix;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final match = _beta.firstMatch(version);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            '${prefix}v${match?.group(1) ?? AppBeta.label(version)}',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: TextStyle(color: color, fontSize: fontSize),
          ),
        ),
        if (match != null) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(color: const Color(0xFFB4530F), borderRadius: BorderRadius.circular(4)),
            child: Text(
              'BETA ${match.group(2)}',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(color: Colors.white, fontSize: fontSize - 2, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ],
    );
  }
}

/// En las betas, abajo en el menú: «Versión de pruebas». Con la barra cerrada
/// se oculta, pero deja su hueco para que los iconos no se muevan.
class FluxerBetaNotice extends StatelessWidget {
  const FluxerBetaNotice({super.key, required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: expanded,
    maintainSize: true,
    maintainAnimation: true,
    maintainState: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.science_outlined, size: 16, color: Color(0xFFFFC107)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              FluxerStrings.of(context).testVersion,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}
