// FluxerPlayer: la barra del inicio nuevo: en el centro, lo que hay para ver, y
// a la derecha buscar, favoritos, ajustes y el avatar, con el resto del menú.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../auth/repositories/user_repository.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/user_avatar_image.dart';
import '../../ui/widgets/user_menu_dialog.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/user_image_url.dart';
import '../fluxer_strings.dart';
import '../motion/fluxer_motion.dart';
import '../sound/fluxer_sounds.dart';
import '../theme/fluxer_decoration.dart';
import '../widgets/fluxer_sidebar_user_tags.dart';
import 'fluxer_home_menu.dart';
import 'fluxer_new_home_metrics.dart';
import 'fluxer_new_home_rows.dart';
import 'fluxer_new_home_tiles.dart';
import 'fluxer_phone_menu.dart';

class FluxerHomeBar extends StatefulWidget {
  const FluxerHomeBar({
    super.key,
    required this.model,
    required this.metrics,
    required this.focusNode,
    required this.focusColor,
    required this.onUp,
    required this.onDown,
    this.iconsShown = 1,
  });

  final FluxerNewHomeModel model;
  final FluxerHomeMetrics metrics;
  final FocusNode focusNode;
  final Color focusColor;
  final bool Function() onUp;
  final bool Function() onDown;

  /// En el móvil, los iconos se van al bajar: cuánto se ven, de 0 a 1.
  final double iconsShown;

  @override
  State<FluxerHomeBar> createState() => _FluxerHomeBarState();
}

typedef _Entry = ({FluxerHomeTile tile, bool selected, bool tab});

class _FluxerHomeBarState extends State<FluxerHomeBar> {
  final _keys = <String, GlobalKey>{};
  bool _focused = false;
  int _index = 0;
  List<_Entry> _entries = const [];

  GlobalKey _keyOf(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  List<_Entry> _build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final model = widget.model;
    _Entry tab(FluxerHomeTab tab, String label) => (
          tile: FluxerHomeTile(id: tab.name, label: label, open: (_) => model.tab = tab),
          selected: model.tab == tab,
          tab: true,
        );
    _Entry link(FluxerHomeTile tile) => (tile: tile, selected: false, tab: true);
    _Entry icon(FluxerHomeTile tile) => (tile: tile, selected: false, tab: false);
    return [
      tab(FluxerHomeTab.all, s.newHomeForYou),
      tab(FluxerHomeTab.movies, s.newHomeMovies),
      tab(FluxerHomeTab.series, s.newHomeSeries),
      for (final tile in [
        ?FluxerHomeLinks.platforms(context),
        ?FluxerHomeLinks.sagas(context),
        ?FluxerHomeLinks.universes(context),
        FluxerHomeLinks.libraries(context),
        FluxerHomeLinks.genres(context),
      ])
        link(tile),
      for (final tile in [
        FluxerHomeLinks.search(context),
        ?FluxerHomeLinks.favorites(context),
        // Con sitio, está en el menú de la izquierda.
        if (!widget.metrics.wide) ?FluxerHomeLinks.group(context),
        FluxerHomeLinks.gear(context),
        FluxerHomeTile(id: 'avatar', label: s.newHomeMenu, open: (context) => unawaited(showFluxerHomeMenu(context, model))),
      ])
        icon(tile),
    ];
  }

  void _reveal() {
    final context = _keys[_entries[_index].tile.id]?.currentContext;
    if (context != null && _entries[_index].tab && !widget.metrics.wide) {
      unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200)));
    }
  }

  /// Desde su sitio, para que su menú salga al lado.
  void _open(FluxerHomeTile tile) => tile.open(_keys[tile.id]?.currentContext ?? context);

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (isActivateKey(event)) {
      _open(_entries[_index].tile);
      return KeyEventResult.handled;
    }
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key.isLeftKey || key.isRightKey) {
      if (key.isLeftKey && _index == 0) FluxerPhoneMenu.enterRail?.call();
      final next = (_index + (key.isRightKey ? 1 : -1)).clamp(0, _entries.length - 1);
      if (next != _index) {
        setState(() => _index = next);
        FluxerMenuSounds.moved();
        _reveal();
      }
      return KeyEventResult.handled;
    }
    if (key.isUpKey) return widget.onUp() ? KeyEventResult.handled : KeyEventResult.ignored;
    if (key.isDownKey) return widget.onDown() ? KeyEventResult.handled : KeyEventResult.ignored;
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries = _build(context);
    _index = _index.clamp(0, entries.length - 1);
    final m = widget.metrics;
    final focused = _focused ? entries[_index].tile.id : null;
    final tabs = [for (final e in entries) if (e.tab) _tab(e, e.tile.id == focused)];
    final icons = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: m.pick(14, 2),
      children: [for (final e in entries) if (!e.tab) _icon(e.tile, e.tile.id == focused)],
    );
    return Focus(
      focusNode: widget.focusNode,
      onKeyEvent: _onKey,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: m.wide ? _wide(tabs, icons) : _narrow(tabs, icons)),
    );
  }

  Color get _pill => Color.alphaBlend(AppColorScheme.onBackground.withValues(alpha: 0.04), AppColorScheme.background).withValues(alpha: 0.85);
  Color get _line => Color.lerp(AppColorScheme.background, const Color(0xFF8AA6E8), 0.4)!;

  Widget _wide(List<Widget> tabs, Widget icons) {
    final m = widget.metrics;
    final k = m.k;
    // Lo que miden los iconos: con sitio, la barra queda centrada en la página.
    final iconsWidth = 320 * k;
    return Padding(
      padding: EdgeInsets.only(left: math.max(m.left, m.safe.left + m.menuButton), right: m.right),
      child: Row(
        children: [
          if (m.size.width >= 1200) SizedBox(width: iconsWidth),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  padding: EdgeInsets.all(math.max(3, 5 * k)),
                  decoration: ShapeDecoration(
                    color: _pill,
                    shape: StadiumBorder(side: BorderSide(color: _line, width: math.max(1, 2 * k))),
                  ),
                  child: _slider(Row(mainAxisSize: MainAxisSize.min, children: tabs)),
                ),
              ),
            ),
          ),
          SizedBox(width: 16 * k),
          if (m.size.width >= 1200)
            SizedBox(width: iconsWidth - 16 * k, child: Align(alignment: Alignment.centerRight, child: FittedBox(fit: BoxFit.scaleDown, child: icons)))
          else
            icons,
        ],
      ),
    );
  }

  Widget _narrow(List<Widget> tabs, Widget icons) {
    final m = widget.metrics;
    final shown = widget.iconsShown;
    return Column(
      children: [
        SizedBox(
          height: m.iconsHeight * shown,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.bottomCenter,
              minHeight: m.iconsHeight,
              maxHeight: m.iconsHeight,
              child: Opacity(
                opacity: shown,
                child: IgnorePointer(
                  ignoring: shown < 0.5,
                  child: Padding(
                    padding: EdgeInsets.only(right: m.right - 6),
                    child: Align(alignment: Alignment.centerRight, child: icons),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Sin los iconos, a la altura del botón del menú.
        SizedBox(width: math.max(0, m.safe.left + m.menuButton - m.left) * (1 - shown)),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.only(left: m.left, right: m.right),
            child: _slider(Row(spacing: 8, children: tabs)),
          ),
        ),
      ],
    );
  }

  /// Lo rojo es uno solo, que resbala hasta la pestaña elegida.
  Widget _slider(Widget tabs) => FluxerTabMarker(
        target: _keyOf(widget.model.tab.name),
        color: AppColorScheme.accent,
        inset: widget.metrics.wide ? 0 : 1,
        child: tabs,
      );

  Widget _tab(_Entry entry, bool focused) {
    final m = widget.metrics;
    final k = m.k;
    final accent = AppColorScheme.accent;
    final dark = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark;
    return _Tap(
      key: _keyOf(entry.tile.id),
      label: entry.tile.label,
      selected: entry.selected,
      onTap: () => entry.tile.open(context),
      builder: (hovered) => AnimatedContainer(
        duration: Duration(milliseconds: FluxerMotion.on(context) ? 300 : 160),
        padding: m.wide
            ? EdgeInsets.symmetric(horizontal: 26 * k, vertical: math.max(7, 12 * k))
            : const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: ShapeDecoration(
          color: entry.selected
              ? accent.withValues(alpha: 0)
              : m.wide
                  ? AppColorScheme.onBackground.withValues(alpha: hovered ? 0.12 : 0)
                  : _pill,
          shape: StadiumBorder(
            side: focused
                ? BorderSide(color: widget.focusColor, width: math.max(2, 3 * k))
                : m.wide
                    ? BorderSide(color: Colors.transparent, width: math.max(2, 3 * k))
                    : BorderSide(color: entry.selected ? accent.withValues(alpha: 0) : _line, width: 2),
          ),
        ),
        child: Text(
          entry.tile.label,
          maxLines: 1,
          style: TextStyle(
            fontSize: math.max(13, m.pick(26, 14)),
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: entry.selected ? (dark ? Colors.white : Colors.black) : AppColorScheme.onBackground.withValues(alpha: 0.92),
          ),
        ),
      ),
    );
  }

  Widget _icon(FluxerHomeTile tile, bool focused) {
    final m = widget.metrics;
    final avatar = tile.id == 'avatar';
    final box = math.max(36.0, m.pick(64, 42));
    // Con adornos del tema detrás, sobre un círculo oscuro.
    final back = !avatar && (FluxerDecoration.active?.home ?? false) ? 0.6 : 0.0;
    return _Tap(
      key: _keyOf(tile.id),
      label: tile.label,
      tooltip: true,
      onTap: () => _open(tile),
      builder: (hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: box,
        height: box,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.alphaBlend(
            AppColorScheme.onBackground.withValues(alpha: hovered ? 0.14 : 0),
            AppColorScheme.background.withValues(alpha: back),
          ),
          border: Border.all(color: focused ? widget.focusColor : Colors.transparent, width: 3),
        ),
        child: Center(
          child: avatar
              ? Stack(
                  clipBehavior: Clip.none,
                  children: [
                    FluxerHomeAvatar(size: box * 0.76),
                    // Con su menú abierto, marcada.
                    Positioned.fill(
                      child: ValueListenableBuilder(
                        valueListenable: FluxerHomeMenu.open,
                        builder: (context, open, _) => open
                            ? DecoratedBox(
                                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColorScheme.accent, width: 3)),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    Positioned(right: -box * 0.1, bottom: -box * 0.1, child: FluxerWornBadge(size: box * 0.4)),
                  ],
                )
              : Icon(
                  tile.icon,
                  size: box * 0.6,
                  color: AppColorScheme.onBackground,
                  shadows: [Shadow(blurRadius: 8, color: AppColorScheme.background)],
                ),
        ),
      ),
    );
  }
}

/// Detrás de [child], una píldora donde está [target]; al cambiar, va hasta la
/// nueva en vez de saltar.
class FluxerTabMarker extends StatefulWidget {
  const FluxerTabMarker({super.key, required this.target, required this.color, required this.child, this.inset = 0});

  final GlobalKey target;
  final Color color;
  final double inset;
  final Widget child;

  @override
  State<FluxerTabMarker> createState() => _FluxerTabMarkerState();
}

class _FluxerTabMarkerState extends State<FluxerTabMarker> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 340), value: 1);
  Rect? _from;
  Rect? _painted;

  @override
  void didUpdateWidget(FluxerTabMarker old) {
    super.didUpdateWidget(old);
    if (identical(old.target, widget.target)) return;
    _from = _painted;
    if (_from != null && FluxerMotion.on(context)) _move.forward(from: 0);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  Rect? _now(RenderObject? base) {
    final box = widget.target.currentContext?.findRenderObject();
    if (base == null || box is! RenderBox || !box.attached || !box.hasSize) return null;
    final to = MatrixUtils.transformRect(box.getTransformTo(base), Offset.zero & box.size).deflate(widget.inset);
    final from = _from;
    if (from == null || !_move.isAnimating) return to;
    final t = _move.value;
    // El borde de delante sale antes: se estira por el camino.
    final head = Curves.easeOutCubic.transform(t), tail = Curves.easeInOutCubic.transform(t);
    final right = to.left > from.left;
    double part(double a, double b, double k) => a + (b - a) * k;
    return Rect.fromLTRB(
      part(from.left, to.left, right ? tail : head),
      part(from.top, to.top, t),
      part(from.right, to.right, right ? head : tail),
      part(from.bottom, to.bottom, t),
    );
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _TabMarkerPainter(this, widget.color), child: widget.child);
}

class _TabMarkerPainter extends CustomPainter {
  _TabMarkerPainter(this.state, this.color) : super(repaint: state._move);

  final _FluxerTabMarkerState state;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = state._painted = state.mounted ? state._now(state.context.findRenderObject()) : null;
    if (rect == null) return;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)), Paint()..color = color);
  }

  // La barra se rehace al cambiar algo suyo: puede haberse movido.
  @override
  bool shouldRepaint(_TabMarkerPainter old) => true;
}

class _Tap extends StatefulWidget {
  const _Tap({super.key, required this.label, required this.onTap, required this.builder, this.selected, this.tooltip = false});

  final String label;
  final bool? selected;
  final bool tooltip;
  final VoidCallback onTap;
  final Widget Function(bool hovered) builder;

  @override
  State<_Tap> createState() => _TapState();
}

class _TapState extends State<_Tap> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final child = Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: widget.builder(_hovered)),
      ),
    );
    return widget.tooltip ? Tooltip(message: widget.label, excludeFromSemantics: true, child: child) : child;
  }
}

/// La foto del usuario, con el adorno del tema.
class FluxerHomeAvatar extends StatelessWidget {
  const FluxerHomeAvatar({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final getIt = GetIt.instance;
    if (!getIt.isRegistered<UserRepository>()) return Icon(Icons.account_circle, size: size);
    final repo = getIt<UserRepository>();
    return StreamBuilder(
      stream: repo.currentUserStream,
      builder: (context, _) {
        final user = repo.currentUser;
        String? url;
        try {
          if (user != null) url = taggedUserImageUrl(getIt<MediaServerClient>(), user);
        } catch (_) {}
        final name = user?.name ?? '';
        return FluxerAvatarDecoration(
          size: size,
          child: ClipOval(
            child: ColoredBox(
              color: AppColorScheme.accent,
              child: SizedBox.square(
                dimension: size,
                child: UserAvatarImage(
                  url: url,
                  size: size,
                  fallback: Center(
                    child: Text(
                      name.isEmpty ? '?' : name[0].toUpperCase(),
                      style: TextStyle(fontSize: size * 0.45, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Lo del menú lateral que no está ya en la barra.
Future<void> showFluxerHomeMenu(BuildContext context, FluxerNewHomeModel model) async {
  if (FluxerHomeMenu.offered) return showUserMenu(context);
  final tiles = FluxerHomeLinks.account(context, model);
  final getIt = GetIt.instance;
  final name = getIt.isRegistered<UserRepository>() ? getIt<UserRepository>().currentUser?.name ?? '' : '';
  final picked = await showFocusRestoringDialog<FluxerHomeTile>(
    context: context,
    builder: (dialog) => Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Material(
          color: AppColorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 300,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 26, 12, 12),
                    child: Row(
                      spacing: 14,
                      children: [
                        const FluxerHomeAvatar(size: 44),
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColorScheme.onSurface),
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final (i, tile) in tiles.indexed) _MenuItem(tile: tile, autofocus: i == 0, onTap: () => Navigator.of(dialog).pop(tile)),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  if (picked != null && context.mounted) picked.open(context);
}

class _MenuItem extends StatefulWidget {
  const _MenuItem({required this.tile, required this.autofocus, required this.onTap});

  final FluxerHomeTile tile;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  State<_MenuItem> createState() => _MenuItemState();
}

class _MenuItemState extends State<_MenuItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => InkWell(
        autofocus: widget.autofocus,
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onTap,
        onFocusChange: (focused) {
          setState(() => _focused = focused);
          if (focused) unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: _focused ? AppColorScheme.accent.withValues(alpha: 0.35) : null,
          ),
          child: Row(
            spacing: 14,
            children: [
              Icon(widget.tile.icon, size: 22, color: AppColorScheme.onSurface),
              Expanded(child: Text(widget.tile.label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColorScheme.onSurface))),
            ],
          ),
        ),
      );
}
