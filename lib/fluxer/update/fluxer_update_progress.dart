// FluxerPlayer: cómo va la descarga de la versión nueva. Con diferencias, la
// barra enseña lo que se aprovecha del APK instalado (ya lleno desde el
// principio), lo descargado y lo que falta; sin ellas, solo lo descargado y
// lo que falta.

import 'package:flutter/material.dart';

import '../fluxer_strings.dart';

class FluxerUpdateProgress extends StatelessWidget {
  const FluxerUpdateProgress({super.key, required this.progress, this.total, this.patch, this.applying = false});

  /// De lo que se baja (0–1); null sin saberlo todavía.
  final double? progress;

  /// Tamaño del archivo entero (bytes), si se sabe.
  final int? total;

  /// Con diferencias: (se aprovecha, se baja), en bytes.
  final (int, int)? patch;

  /// Ya bajado: preparando la instalación.
  final bool applying;

  static const _reusedColor = Color(0xFF7B9FE0);
  static const _downloadedColor = Color(0xFF00E5FF);
  static const _pendingColor = Color(0xFF1E6BFF);

  static String _mb(num bytes) => '${(bytes / (1024 * 1024)).round()} MB';

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final p = applying ? 1.0 : progress;
    final reused = patch?.$1 ?? 0;
    final toDownload = patch?.$2 ?? total;
    final done = p != null && toDownload != null ? (toDownload * p).round() : null;
    final whole = reused + (toDownload ?? 0);

    final String summary;
    if (applying) {
      summary = s.updateApplying;
    } else if (done != null && toDownload != null) {
      summary = s.updateMbOf((done / (1024 * 1024)).round(), (toDownload / (1024 * 1024)).round());
    } else if (p != null) {
      summary = '${(p * 100).round()} %';
    } else {
      summary = s.updatePreparing;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          summary,
          textAlign: TextAlign.end,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _downloadedColor),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 20,
            child: whole > 0 && p != null
                ? Row(
                    children: [
                      if (reused > 0) _segment(reused / whole, _reusedColor),
                      _segment((toDownload ?? 0) * p / whole, _downloadedColor),
                      _segment((toDownload ?? 0) * (1 - p) / whole, _pendingColor),
                    ],
                  )
                : LinearProgressIndicator(
                    value: p,
                    minHeight: 20,
                    color: _downloadedColor,
                    backgroundColor: _pendingColor,
                  ),
          ),
        ),
        if (done != null && toDownload != null) ...[
          const SizedBox(height: 16),
          if (reused > 0) _legend(_reusedColor, s.updateOnDevice, _mb(reused)),
          _legend(_downloadedColor, s.updateDownloaded, _mb(done)),
          _legend(_pendingColor, s.updateToDownload, _mb(toDownload - done)),
        ],
      ],
    );
  }

  static Widget _segment(double fraction, Color color) {
    final flex = (fraction * 1000).round();
    if (flex <= 0) return const SizedBox.shrink();
    return Expanded(
      flex: flex,
      child: ColoredBox(color: color, child: const SizedBox.expand()),
    );
  }

  static Widget _legend(Color color, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
        Text(value, style: const TextStyle(fontSize: 15, fontFeatures: [FontFeature.tabularFigures()])),
      ],
    ),
  );
}
