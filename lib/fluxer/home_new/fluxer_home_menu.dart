// FluxerPlayer: el menú del perfil con el inicio nuevo. Es uno solo, se abra
// desde la foto de arriba, la de abajo o cualquier otro sitio: la cuenta, las
// demás cuentas y las opciones. Lo de cambiar de cuenta, la foto y cerrar
// sesión lo pone user_menu_dialog.dart; aquí, cómo se ve.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/bottom_nav/bottom_nav_metrics.dart';
import '../../ui/widgets/bottom_nav/bottom_nav_sheet.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/profile_carousel.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../app_login/fluxer_profile_panel.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_servers.dart';
import '../theme/fluxer_decoration.dart';
import '../widgets/fluxer_sidebar_version.dart';
import 'fluxer_new_home.dart';
import 'fluxer_new_home_tiles.dart';

class FluxerHomeMenu extends StatelessWidget {
  const FluxerHomeMenu({
    super.key,
    required this.hero,
    required this.card,
    required this.accounts,
    required this.active,
    required this.tiles,
    required this.settings,
    required this.edit,
    required this.busy,
    required this.onAccount,
    required this.onAdd,
    required this.onSignOut,
    required this.onTile,
  });

  /// Con un servidor de Fluxer. Si no, los de siempre.
  static bool get offered => FluxerNewHome.enabled && FluxerServers.activeIsFluxer;

  /// Abierto: la foto que lo abre se queda marcada.
  static final open = ValueNotifier<bool>(false);

  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) async {
    open.value = true;
    try {
      return PlatformDetection.useMobileUi
          ? await _sheet<T>(context, builder)
          : await showFocusRestoringDialog<T>(context: context, builder: builder);
    } finally {
      open.value = false;
    }
  }

  // Como la hoja de la barra de abajo, pero a todo lo alto.
  static Future<T?> _sheet<T>(BuildContext context, WidgetBuilder builder) {
    final attached = GetIt.instance<UserPreferences>().get(UserPreferences.bottomNavbarStyle) == BottomNavbarStyle.strip;
    return showFocusRestoringModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (sheet) {
        final media = MediaQuery.of(sheet);
        final side = attached ? 0.0 : BottomNavMetrics.floatingInset;
        // Tapa la barra de abajo: así cabe entero.
        final bottom = attached ? 0.0 : media.padding.bottom + 8;
        const radius = Radius.circular(BottomNavMetrics.hubRadius);
        return Padding(
          padding: EdgeInsets.fromLTRB(side + media.padding.left, 0, side + media.padding.right, bottom),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: BottomNavMetrics.dockMaxWidth,
                maxHeight: media.size.height - media.padding.top - 8 - bottom,
              ),
              child: Material(
                color: fluxerSheetColor,
                shape: RoundedRectangleBorder(
                  borderRadius: attached ? const BorderRadius.vertical(top: radius) : const BorderRadius.all(radius),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: EdgeInsets.only(bottom: attached ? media.padding.bottom : 0),
                  child: builder(sheet),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  final Widget hero;
  final Widget card;
  final List<ProfileEntry> accounts;
  final int active;
  final List<FluxerHomeTile> tiles;

  /// Abajo, a la izquierda de la versión.
  final FluxerHomeTile settings;

  /// Arriba a la derecha, siempre a la vista.
  final FluxerHomeTile? edit;
  final bool busy;
  final ValueChanged<int> onAccount;
  final VoidCallback onAdd;
  final VoidCallback onSignOut;
  final ValueChanged<FluxerHomeTile> onTile;

  @override
  Widget build(BuildContext context) => PlatformDetection.useMobileUi
      ? _narrow(context)
      : _WithNode(builder: (context, top) => _wide(context, top));

  // La foto, con el adorno del tema, sobre la tarjeta.
  Widget _panel() => FluxerProfilePanel(
        hero: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            hero,
            const IgnorePointer(child: FluxerAvatarDecoration(size: 120, child: SizedBox.square(dimension: 120))),
          ],
        ),
        card: card,
      );

  Widget _accounts(BuildContext context, {required bool center}) {
    final l10n = AppLocalizations.of(context);
    final children = [
      for (final (i, account) in accounts.indexed)
        _Account(
          key: ValueKey(account.id),
          label: account.name,
          onTap: busy || i == active ? null : () => onAccount(i),
          selected: i == active,
          child: ProfileAvatar(entry: account, decodeSize: 52),
        ),
      _Account(
        label: FluxerStrings.of(context).addShort,
        onTap: busy ? null : onAdd,
        child: Icon(Icons.add, size: 24, color: AppColorScheme.onSurface.withValues(alpha: 0.85)),
      ),
    ];
    return Row(
      mainAxisAlignment: center ? MainAxisAlignment.center : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ),
        ),
        // Fuera de lo que se desliza: con muchas cuentas también se ve.
        _Account(
          label: l10n.signOut,
          color: _red,
          onTap: busy ? null : onSignOut,
          child: const Icon(Icons.logout_rounded, size: 22, color: _red),
        ),
      ],
    );
  }

  static const _red = Color(0xFFFF8A8A);

  // Ajustes y, a su derecha, la versión o el botón de actualizar.
  Widget _bottomLine() => Row(
        spacing: 8,
        children: [
          _MenuButton(icon: Icon(settings.icon), label: settings.label, onTap: () => onTile(settings)),
          const Expanded(child: FluxerSidebarVersion(expanded: true, inline: true)),
        ],
      );

  Widget _edit(FluxerHomeTile edit, [FocusNode? node]) => _Pressable(
        node: node,
        label: edit.label,
        onTap: () => onTile(edit),
        builder: (lit) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: Color.alphaBlend(lit ? AppColorScheme.accent.withValues(alpha: 0.35) : AppColorScheme.onSurface.withValues(alpha: 0.09), fluxerSheetColor),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: lit ? AppColorScheme.accent : AppColorScheme.onSurface.withValues(alpha: 0.14), width: lit ? 2 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              Icon(edit.icon, size: 16, color: AppColorScheme.onSurface),
              Text(edit.label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColorScheme.onSurface)),
            ],
          ),
        ),
      );

  Widget _tile(FluxerHomeTile tile, {bool autofocus = false}) => _MenuButton(
        key: ValueKey(tile.id),
        icon: Icon(tile.icon),
        label: tile.label,
        tall: true,
        autofocus: autofocus,
        onTap: () => onTile(tile),
      );

  Widget _narrow(BuildContext context) {
    const side = 14.0;
    Widget inset(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: side), child: child);
    final body = SingleChildScrollView(
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // El gorro o el aro del tema asoman por encima de la foto.
            // Y en pantallas estrechas, por debajo del botón de arriba.
            SizedBox(height: MediaQuery.sizeOf(context).width < 370 ? 44 : (FluxerDecoration.active?.avatar != null ? 40 : 14)),
            inset(_panel()),
            const SizedBox(height: 14),
            inset(_accounts(context, center: true)),
            const SizedBox(height: 10),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(16) + 62,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: side),
                itemCount: tiles.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => SizedBox(width: 88, child: _tile(tiles[i])),
              ),
            ),
          ],
      ),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BottomNavSheetGrabber(color: AppColorScheme.onSurface),
              Flexible(child: body),
              // Siempre a la vista.
              Padding(padding: const EdgeInsets.fromLTRB(side, 10, side, 12), child: _bottomLine()),
            ],
          ),
          if (edit case final edit?) Positioned(top: 8, right: 8, child: _edit(edit)),
        ],
      ),
    );
  }

  /// Las medidas son de una ventana de 1100: si no cabe, se hace pequeña entera.
  Widget _wide(BuildContext context, FocusNode top) {
    const width = 1100.0;
    // Hasta cinco, en una línea.
    final columns = tiles.length <= 5 ? tiles.length : 4;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: width,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: Material(
                color: fluxerSheetColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(36, 40, 36, 28),
                      child: Row(
                        spacing: 36,
                        children: [
                          SizedBox(width: 440, child: _panel()),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  FluxerStrings.of(context).switchProfile,
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColorScheme.onSurface.withValues(alpha: 0.65)),
                                ),
                                const SizedBox(height: 10),
                                // Con el mando, arriba de las cuentas está el botón de la esquina.
                                Focus(
                                  canRequestFocus: false,
                                  skipTraversal: true,
                                  onKeyEvent: (_, event) {
                                    if (edit == null || event is KeyUpEvent || event.logicalKey != LogicalKeyboardKey.arrowUp) return KeyEventResult.ignored;
                                    top.requestFocus();
                                    return KeyEventResult.handled;
                                  },
                                  child: _accounts(context, center: false),
                                ),
                                const SizedBox(height: 18),
                                for (var row = 0; row < tiles.length; row += columns) ...[
                                  if (row > 0) const SizedBox(height: 12),
                                  Row(
                                    spacing: 12,
                                    children: [
                                      for (var i = row; i < row + columns; i++)
                                        Expanded(
                                          child: i < tiles.length
                                              ? SizedBox(height: 92, child: _tile(tiles[i], autofocus: i == 0))
                                              : const SizedBox.shrink(),
                                        ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 12),
                                _bottomLine(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 14,
                      right: 14,
                      child: Row(
                        spacing: 8,
                        children: [
                          if (edit case final edit?) _edit(edit, top),
                          if (!PlatformDetection.isTV)
                            IconButton(
                              icon: const Icon(Icons.close),
                              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Antes de cerrar sesión: solo esta cuenta o, si hay más, todas.
Future<bool?> confirmFluxerSignOut(BuildContext context, {required String name, required bool several}) {
  final l10n = AppLocalizations.of(context);
  return showFocusRestoringDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(l10n.signOut),
      content: Text(FluxerStrings.of(context).signOutAsk(name)),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialog).pop(), child: Text(l10n.cancel)),
        if (several) TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: Text(l10n.signOutAllUsers)),
        FilledButton(autofocus: true, onPressed: () => Navigator.of(dialog).pop(false), child: Text(l10n.signOut)),
      ],
    ),
  );
}

class _WithNode extends StatefulWidget {
  const _WithNode({required this.builder});

  final Widget Function(BuildContext context, FocusNode node) builder;

  @override
  State<_WithNode> createState() => _WithNodeState();
}

class _WithNodeState extends State<_WithNode> {
  final _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _node);
}

/// Se pulsa con el dedo, el ratón, el teclado o el mando.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.label, required this.onTap, required this.builder, this.selected, this.autofocus = false, this.node});

  final String label;
  final VoidCallback? onTap;
  final bool? selected;
  final bool autofocus;
  final FocusNode? node;
  final Widget Function(bool lit) builder;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: widget.selected,
        enabled: widget.onTap != null,
        label: widget.label,
        excludeSemantics: true,
        onTap: widget.onTap,
        child: Focus(
          focusNode: widget.node,
          autofocus: widget.autofocus,
          canRequestFocus: widget.onTap != null && !PlatformDetection.useMobileUi,
          onFocusChange: (focused) {
            setState(() => _focused = focused);
            if (focused) unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
          },
          onKeyEvent: (_, event) {
            if (!isActivateKey(event)) return KeyEventResult.ignored;
            if (event is KeyDownEvent) widget.onTap?.call();
            return KeyEventResult.handled;
          },
          child: MouseRegion(
            cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: widget.builder(widget.onTap != null && (_focused || _hovered)),
            ),
          ),
        ),
      );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({super.key, required this.icon, required this.label, required this.onTap, this.tall = false, this.autofocus = false});

  final Widget icon;
  final String label;
  final VoidCallback? onTap;

  /// Con el icono encima del nombre.
  final bool tall;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final ink = AppColorScheme.onSurface;
    final accent = AppColorScheme.accent;
    final mobile = PlatformDetection.useMobileUi;
    // El nombre entero, aunque la letra salga algo más pequeña.
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, maxLines: 1, style: TextStyle(fontSize: mobile ? 12.5 : 14.5, fontWeight: FontWeight.w600, color: ink)),
    );
    return _Pressable(
      label: label,
      onTap: onTap,
      autofocus: autofocus,
      builder: (lit) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: tall ? null : (mobile ? 44 : 54),
        padding: EdgeInsets.symmetric(horizontal: tall ? 8 : 14),
        decoration: BoxDecoration(
          color: lit ? Color.alphaBlend(accent.withValues(alpha: 0.35), fluxerSheetColor) : AppColorScheme.onSurface.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: lit ? accent : AppColorScheme.onSurface.withValues(alpha: 0.06), width: 2),
        ),
        child: tall
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 7,
                children: [
                  IconTheme(data: IconThemeData(size: mobile ? 26 : 30, color: Color.lerp(accent, Colors.white, 0.3)), child: icon),
                  text,
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                spacing: mobile ? 5 : 9,
                children: [
                  IconTheme(data: IconThemeData(size: mobile ? 17 : 21, color: ink), child: icon),
                  Flexible(child: text),
                ],
              ),
      ),
    );
  }
}

class _Account extends StatelessWidget {
  const _Account({super.key, required this.label, required this.onTap, required this.child, this.selected = false, this.color});

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final onSurface = color ?? AppColorScheme.onSurface;
    return _Pressable(
      label: label,
      selected: selected,
      onTap: onTap,
      builder: (lit) => SizedBox(
        // En pantallas muy estrechas, para que quepan cuatro.
        width: MediaQuery.sizeOf(context).width < 370 ? 66 : 74,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Container(
              width: 52,
              height: 52,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? AppColorScheme.accent
                      : lit
                          ? Colors.white
                          : onSurface.withValues(alpha: 0.3),
                  width: selected || lit ? 2.5 : 1.5,
                ),
              ),
              child: child,
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 74),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: onSurface.withValues(alpha: selected || lit ? 1 : 0.7)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
