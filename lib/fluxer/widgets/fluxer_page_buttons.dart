// FluxerPlayer: arriba a la izquierda de cada pantalla que no es Inicio. La
// primera encima del inicio lleva la casita; las que se abren desde otra, la
// flecha (un paso atrás) y la casita (a Inicio directamente).
//
// Con el mando, subir desde lo alto de la pantalla lleva aquí y no al menú.

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/navigation/route_lifecycle_observer.dart';
import '../../ui/widgets/left_sidebar.dart';
import '../../ui/widgets/nav_styles/nav_button_style.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/overlay_color_palette.dart';
import 'fluxer_first_screen.dart';

class FluxerPageButtons extends StatefulWidget {
  const FluxerPageButtons({super.key, required this.visible, this.faded = false, required this.contentFocusNode});

  /// Escondidos, tampoco se llega a ellos con el mando.
  final bool visible;

  /// Fuera de la vista porque se ha bajado, pero subiendo se llega.
  final bool faded;
  final FocusNode contentFocusNode;

  @override
  State<FluxerPageButtons> createState() => FluxerPageButtonsState();
}

class FluxerPageButtonsState extends State<FluxerPageButtons> with RouteAware {
  // skipTraversal: solo se llega subiendo desde arriba del todo, no por estar
  // más cerca que otra cosa.
  final _back = FocusNode(debugLabel: 'FluxerPageBack', skipTraversal: true);
  final _home = FocusNode(debugLabel: 'FluxerPageHome', skipTraversal: true);
  final _group = FocusNode(debugLabel: 'FluxerPageButtons', canRequestFocus: false, skipTraversal: true);
  late final VoidCallback _toButtons = () => focusButtons();
  VoidCallback? _previousNavbar;
  VoidCallback? _previousAvatar;
  FocusNode? _previousFocus;
  bool _hadFocus = false;

  @override
  void initState() {
    super.initState();
    _previousNavbar = NavigationLayout.focusNavbarNotifier.value;
    _previousAvatar = NavigationLayout.focusNavbarAvatarNotifier.value;
    _takeNavbar();
    NavigationLayout.chromeFocusRoots.add(_group);
    FocusManager.instance.addListener(_trackFocus);
  }

  // Las pantallas piden el menú por aquí: en ellas, son estos botones y nunca
  // el menú de Inicio, que sigue montado debajo.
  void _takeNavbar() {
    NavigationLayout.focusNavbarNotifier.value = _toButtons;
    NavigationLayout.focusNavbarAvatarNotifier.value = _toButtons;
  }

  @override
  void didPopNext() => _takeNavbar();

  @override
  void dispose() {
    if (identical(NavigationLayout.focusNavbarNotifier.value, _toButtons)) {
      NavigationLayout.focusNavbarNotifier.value = _previousNavbar;
    }
    if (identical(NavigationLayout.focusNavbarAvatarNotifier.value, _toButtons)) {
      NavigationLayout.focusNavbarAvatarNotifier.value = _previousAvatar;
    }
    NavigationLayout.chromeFocusRoots.remove(_group);
    FocusManager.instance.removeListener(_trackFocus);
    // Quien lo escucha se redibuja, y a media retirada no se puede.
    if (_hadFocus) {
      SchedulerBinding.instance.addPostFrameCallback((_) => LeftSidebar.isFocusedNotifier.value = false);
    }
    _back.dispose();
    _home.dispose();
    _group.dispose();
    super.dispose();
  }

  void _trackFocus() {
    if (!_group.hasFocus) {
      final primary = FocusManager.instance.primaryFocus;
      if (primary != null && !primary.skipTraversal && primary.ancestors.contains(widget.contentFocusNode)) {
        _previousFocus = primary;
      }
    }
    if (_group.hasFocus == _hadFocus) return;
    _hadFocus = _group.hasFocus;
    LeftSidebar.isFocusedNotifier.value = _hadFocus;
  }

  /// Falso si no están a la vista. A la izquierda ya no hay nada: ir hacia
  /// allí tampoco trae aquí.
  bool focusButtons() {
    if (!mounted || !widget.visible) return false;
    if (HardwareKeyboard.instance.isLogicalKeyPressed(LogicalKeyboardKey.arrowLeft)) return false;
    final node = _back.context != null ? _back : _home;
    if (node.context == null) return false;
    node.requestFocus();
    return true;
  }

  void _toContent() {
    if (NavigationLayout.focusDetailsPlayButton()) return;
    final previous = _previousFocus;
    if (previous != null && _ready(previous)) return previous.requestFocus();
    widget.contentFocusNode.traversalDescendants.where(_ready).firstOrNull?.requestFocus();
  }

  static bool _ready(FocusNode node) {
    if (node is FocusScopeNode || !node.canRequestFocus || node.context?.mounted != true) return false;
    final box = node.context!.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize;
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key.isDownKey) {
      _toContent();
    } else if (key.isRightKey) {
      _back.hasFocus ? _home.requestFocus() : _toContent();
    } else if (key.isLeftKey) {
      if (_home.hasFocus && _back.context != null) _back.requestFocus();
    } else if (!key.isUpKey) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final first = fluxerFirstScreen(context);
    return RouteListener(
      listener: this,
      child: IgnorePointer(
        ignoring: !widget.visible || widget.faded,
        child: ExcludeFocus(
          excluding: !widget.visible,
          child: AnimatedOpacity(
            opacity: widget.visible && !widget.faded ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: Focus(
              focusNode: _group,
              onKeyEvent: _onKey,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  if (!first)
                    _RoundButton(
                      key: const Key('fluxer_page_back'),
                      icon: Icons.arrow_back,
                      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                      focusNode: _back,
                      onTap: () => context.popOrHome(),
                    ),
                  _RoundButton(
                    key: const Key('fluxer_page_home'),
                    icon: Icons.home,
                    tooltip: AppLocalizations.of(context).home,
                    focusNode: _home,
                    onTap: () => first ? context.popOrHome() : context.go(Destinations.home),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatefulWidget {
  const _RoundButton({super.key, required this.icon, required this.tooltip, required this.focusNode, required this.onTap});

  final IconData icon;
  final String tooltip;
  final FocusNode focusNode;
  final VoidCallback onTap;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final prefs = GetIt.instance<UserPreferences>();
    final solid = OverlayColorPalette.resolveColor(prefs.get(UserPreferences.navbarColor))
        .withValues(alpha: prefs.get(UserPreferences.navbarOpacity) / 100.0);
    final face = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: _lit ? Colors.white : AppColorScheme.navFill(solid),
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Icon(widget.icon, size: 20, color: _lit ? Colors.black : Colors.white),
    );
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => _update(hovered: true),
          onExit: (_) => _update(hovered: false),
          child: Focus(
            focusNode: widget.focusNode,
            onFocusChange: (_) => _update(),
            onKeyEvent: (_, event) {
              if (!isActivateKey(event)) return KeyEventResult.ignored;
              widget.onTap();
              return KeyEventResult.handled;
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: AppColorScheme.navSurface == ThemeNavSurface.glass && !_lit
                  ? navGlassPane(radius: 20, fallback: solid, child: face)
                  : face,
            ),
          ),
        ),
      ),
    );
  }

  bool _hovered = false;

  void _update({bool? hovered}) {
    if (hovered != null) _hovered = hovered;
    final lit = _hovered || widget.focusNode.hasFocus;
    if (mounted && lit != _lit) setState(() => _lit = lit);
  }
}
