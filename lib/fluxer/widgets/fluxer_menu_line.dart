// FluxerPlayer: la línea que separa, en los menús de un título, lo que no es suyo.

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

class FluxerMenuLine extends StatelessWidget {
  const FluxerMenuLine({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: 13, indent: 20, endIndent: 20, color: AppColorScheme.onSurface.withValues(alpha: 0.18));
}
