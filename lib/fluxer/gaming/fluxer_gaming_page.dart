// FluxerPlayer: el marco de las pantallas de logros, avatares y quiz: a
// pantalla completa, sin el menú, con las medidas de «Temáticas».

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';

/// [s], la escala; [side], el margen de los lados; [wide], con sitio para columnas.
typedef FluxerPageSize = ({double s, double side, bool wide, double width, double height});

class FluxerGamingPage extends StatelessWidget {
  const FluxerGamingPage({super.key, required this.title, required this.builder, this.ready = true, this.onBack, this.trailing, this.trailingAtEnd = false, this.home = false});

  final String title;

  /// Al lado del título; en el móvil, debajo.
  final Widget Function(FluxerPageSize size)? trailing;

  /// Al otro lado de la pantalla, no junto al título.
  final bool trailingAtEnd;
  final Widget Function(BuildContext context, FluxerPageSize size) builder;

  /// Sin datos aún: el foco no se queda en el botón de arriba.
  final bool ready;

  /// Null: el botón lleva al inicio.
  final VoidCallback? onBack;

  /// Con sitio, también la casita al lado de la flecha.
  final bool home;

  @override
  Widget build(BuildContext context) {
    final accent = AppColorScheme.accent;
    Widget light(Alignment center, double radius, double alpha) => Positioned.fill(
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: center,
              radius: radius,
              colors: [
                accent.withValues(alpha: alpha),
                accent.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: Stack(
        children: [
          light(const Alignment(0.5, -1.3), 0.9, 0.2),
          light(const Alignment(-1.2, 1.2), 0.7, 0.14),
          // Con el margen de abajo: si no, los botones de Android tapan lo último («Mis estadísticas»).
          SafeArea(child: LayoutBuilder(builder: _page)),
        ],
      ),
    );
  }

  Widget _page(BuildContext context, BoxConstraints box) {
    final wide = box.maxWidth >= 700 && box.maxHeight >= 380;
    final scale = GetIt.instance<UserPreferences>().get(UserPreferences.desktopUiScale).scaleFactor;
    final s = wide ? math.min(box.maxHeight / 720, box.maxWidth / 1280).clamp(0.72, 1.6) * scale : 1.0;
    final size = (s: s, side: wide ? 52 * s : 16.0, wide: wide, width: box.maxWidth, height: box.maxHeight);
    final l10n = AppLocalizations.of(context);
    final trailing = this.trailing?.call(size);
    // Abierta encima de otra (desde el resumen, por ejemplo): se vuelve a ella.
    final navigator = Navigator.of(context);
    final back = onBack ?? (navigator.canPop() ? navigator.pop : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(size.side - 8, wide ? 16 * s : 8, size.side, 0),
          child: Row(
            spacing: 8 * s,
            children: [
              ExcludeFocus(
                excluding: !ready,
                child: FocusableToolbarButton(
                  icon: back == null ? Icons.home : Icons.arrow_back,
                  size: 42 * s,
                  iconSize: 24 * s,
                  tooltip: back == null ? l10n.home : l10n.back,
                  onTap: back ?? () => context.go(Destinations.home),
                ),
              ),
              if (home && wide && back != null)
                FocusableToolbarButton(
                  icon: Icons.home,
                  size: 42 * s,
                  iconSize: 24 * s,
                  tooltip: l10n.home,
                  onTap: () => context.go(Destinations.home),
                ),
              Flexible(
                fit: wide && trailingAtEnd ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColorScheme.onBackground, fontSize: wide ? 28 * s : 22, fontWeight: FontWeight.w700),
                ),
              ),
              if (wide && trailing != null)
                Padding(
                  padding: EdgeInsets.only(left: 12 * s),
                  child: trailing,
                ),
            ],
          ),
        ),
        if (!wide && trailing != null) Padding(padding: EdgeInsets.fromLTRB(size.side, 4, size.side, 0), child: trailing),
        Expanded(child: builder(context, size)),
      ],
    );
  }
}

/// «36 de 60 conseguidos», con su barra.
class FluxerGamingCount extends StatelessWidget {
  const FluxerGamingCount({super.key, required this.label, required this.part, required this.scale});

  final String label;

  /// Null: solo el texto.
  final double? part;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final part = this.part;
    final color = AppColorScheme.onBackground;
    final size = math.max(12.0, 15 * scale);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        Text(
          label,
          style: TextStyle(color: color.withValues(alpha: 0.8), fontSize: size),
        ),
        if (part != null) ...[
          SizedBox(
            width: 110 + 60 * (scale - 0.7),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: part, minHeight: 6, color: AppColorScheme.accent, backgroundColor: color.withValues(alpha: 0.15)),
            ),
          ),
          Text(
            '${(part * 100).floor()} %',
            style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w700),
          ),
        ],
      ],
    );
  }
}
