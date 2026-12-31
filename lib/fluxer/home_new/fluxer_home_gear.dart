// FluxerPlayer: el menú de la rueda del inicio nuevo y del botón «Ajustes»:
// los ajustes, ordenar Inicio y el tamaño de las tarjetas, que se cambia ahí
// mismo y se ve detrás. Es el mismo ajuste que en Ajustes › Inicio.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../data/services/plugin_sync_service.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../util/focus/dpad_keys.dart';
import '../fluxer_strings.dart';
import 'fluxer_new_home_tiles.dart';

enum FluxerGearChoice { settings, arrange }

/// Lo abre junto a lo pulsado: la rueda de la barra o el botón de abajo.
Future<void> showFluxerHomeGear(BuildContext context, {bool showSettings = true}) async {
  final settings = FluxerHomeLinks.settings(context);
  final edit = FluxerHomeLinks.edit(context);
  final picked = await pickFluxerHomeGear(context, edit: edit != null, settings: showSettings);
  if (picked == null || !context.mounted) return;
  (picked == FluxerGearChoice.arrange ? edit : settings)?.open(context);
}

/// El menú, sin abrir lo elegido. Con [aside], a la derecha de lo pulsado, como
/// en el menú lateral; con [at], donde se ha pulsado. Sin [settings], solo lo
/// del inicio. Empieza siempre en lo primero.
Future<FluxerGearChoice?> pickFluxerHomeGear(
  BuildContext context, {
  required bool edit,
  bool settings = true,
  bool aside = false,
  Offset? at,
}) {
  final anchor = at == null ? _anchorOf(context) : at & Size.zero;
  return showFocusRestoringDialog<FluxerGearChoice>(
    context: context,
    // Poco oscuro: el inicio se ve cambiar.
    barrierColor: Colors.black26,
    useSafeArea: false,
    builder: (dialog) => CustomSingleChildLayout(
      delegate: _Beside(anchor, MediaQuery.paddingOf(dialog), aside),
      // Con OK aún pulsado (se abre dejándolo), que no elija solo.
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) =>
            event is KeyRepeatEvent && !event.logicalKey.isDirectional ? KeyEventResult.handled : KeyEventResult.ignored,
        child: FluxerHomeGear(edit: edit, settings: settings, onPick: Navigator.of(dialog).pop),
      ),
    ),
  );
}

/// Dónde está lo pulsado. Con el mando llega la página entera: se busca dentro
/// el botón enfocado.
Rect? _anchorOf(BuildContext context) {
  Element? tile;
  void look(Element element) {
    if (tile != null) return;
    if (element.widget case FluxerHomeTileView(focused: true)) {
      tile = element;
    } else {
      element.visitChildElements(look);
    }
  }

  if (context.widget is! FluxerHomeTileView) context.visitChildElements(look);
  final box = (tile ?? context).findRenderObject();
  return box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
}

/// Debajo de lo pulsado; si no cabe, encima. Siempre entero.
class _Beside extends SingleChildLayoutDelegate {
  const _Beside(this.anchor, this.safe, this.aside);

  final Rect? anchor;
  final EdgeInsets safe;
  final bool aside;

  static const _margin = 12.0;
  static const _space = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(constraints.biggest).deflate(safe + const EdgeInsets.all(_margin));

  @override
  Offset getPositionForChild(Size size, Size child) {
    final left = safe.left + _margin;
    final top = safe.top + _margin;
    final right = math.max(left, size.width - safe.right - _margin - child.width);
    final bottom = math.max(top, size.height - safe.bottom - _margin - child.height);
    final at = anchor;
    if (at == null) return Offset(right, top);
    if (aside) return Offset((at.right + _space).clamp(left, right), (at.bottom - child.height).clamp(top, bottom));
    final below = at.bottom + _space;
    return Offset(
      (at.center.dx - child.width / 2).clamp(left, right),
      (below <= bottom ? below : at.top - _space - child.height).clamp(top, bottom),
    );
  }

  @override
  bool shouldRelayout(_Beside old) => old.anchor != anchor || old.safe != safe || old.aside != aside;
}

class FluxerHomeGear extends StatelessWidget {
  const FluxerHomeGear({super.key, required this.edit, required this.onPick, this.settings = true});

  /// «Ordenar Inicio» sale solo si han llegado las filas del Hub.
  final bool edit;

  /// «Mostrar ajustes»: no sale al pulsar una fila.
  final bool settings;
  final ValueChanged<FluxerGearChoice> onPick;

  /// Los mismos nombres que en Ajustes › Inicio.
  static String nameOf(AppLocalizations l10n, PosterSize size) => switch (size) {
        PosterSize.small => l10n.small,
        PosterSize.medium => l10n.medium,
        PosterSize.large => l10n.large,
        PosterSize.extraLarge => l10n.extraLarge,
        PosterSize.grandparents => l10n.uiScaleGrandparents,
      };

  static void _set(PosterSize size) {
    final getIt = GetIt.instance;
    unawaited(getIt<UserPreferences>().set(UserPreferences.posterSize, size));
    if (!getIt.isRegistered<PluginSyncService>()) return;
    final sync = getIt<PluginSyncService>();
    if (sync.pluginAvailable) unawaited(sync.pushSettings(getIt<MediaServerClient>()));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = FluxerStrings.of(context);
    final prefs = GetIt.instance<UserPreferences>();
    final ink = AppColorScheme.onSurface;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Material(
        color: AppColorScheme.surface,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: ink.withValues(alpha: 0.14))),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 330,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (settings) _Press(
                  autofocus: true,
                  onTap: () => onPick(FluxerGearChoice.settings),
                  child: _line(Icons.tune_rounded, s.showSettings),
                ),
                if (edit) _Press(autofocus: !settings, onTap: () => onPick(FluxerGearChoice.arrange), child: _line(Icons.swap_vert_rounded, s.arrangeHome)),
                Divider(height: 13, indent: 12, endIndent: 12, color: ink.withValues(alpha: 0.14)),
                ListenableBuilder(
                  listenable: prefs,
                  builder: (context, _) {
                    final now = prefs.get(UserPreferences.posterSize);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _line(Icons.photo_size_select_large, l10n.cardSize, value: nameOf(l10n, now)),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                          child: Row(
                            spacing: 6,
                            children: [
                              for (final size in PosterSize.values)
                                Expanded(
                                  child: _Press(
                                    label: nameOf(l10n, size),
                                    selected: size == now,
                                    onTap: () => _set(size),
                                    child: _card(size, size == now),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text, {String? value}) {
    final ink = AppColorScheme.onSurface;
    return Container(
      constraints: const BoxConstraints(minHeight: 46),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        spacing: 14,
        children: [
          Icon(icon, size: 22, color: ink),
          Expanded(child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink))),
          if (value != null) Text(value, style: TextStyle(fontSize: 14, color: ink.withValues(alpha: 0.75))),
        ],
      ),
    );
  }

  /// Una tarjeta, más grande cuanto mayor es el tamaño.
  Widget _card(PosterSize size, bool selected) {
    final accent = AppColorScheme.accent;
    final dark = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark;
    final ink = !selected ? AppColorScheme.onSurface : dark ? Colors.white : Colors.black;
    final height = 12.0 + 5 * size.index;
    return Container(
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? accent : AppColorScheme.onSurface.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Container(
        width: height * 2 / 3,
        height: height,
        decoration: BoxDecoration(border: Border.all(color: ink, width: 2), borderRadius: BorderRadius.circular(3)),
      ),
    );
  }
}

/// Se pulsa con el ratón, el dedo o el mando; lo enfocado lleva un marco.
class _Press extends StatefulWidget {
  const _Press({required this.onTap, required this.child, this.label, this.selected, this.autofocus = false});

  final VoidCallback onTap;
  final Widget child;

  /// Para los que solo llevan un dibujo.
  final String? label;
  final bool? selected;
  final bool autofocus;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final press = Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: InkWell(
        autofocus: widget.autofocus,
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onTap,
        onFocusChange: (focused) {
          setState(() => _focused = focused);
          if (focused) unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
        },
        child: Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _focused ? AppColorScheme.onSurface : Colors.transparent, width: 2),
          ),
          child: widget.child,
        ),
      ),
    );
    final label = widget.label;
    return label == null ? press : Tooltip(message: label, excludeFromSemantics: true, child: press);
  }
}
