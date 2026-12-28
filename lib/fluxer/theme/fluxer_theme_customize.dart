// FluxerPlayer: «Personalizar»: lo que se puede cambiar del tema puesto, en una
// lista corta; al entrar en una opción, sus valores ocupan el sitio de la lista
// y la app se ve con cada uno según se pasa por él. La misma para Ajustes y
// para el asistente ([brand], con los colores de Fluxer).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/settings/preference_tiles.dart';
import '../../ui/widgets/settings/settings_preview_scope.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../setup/fluxer_setup_welcome.dart';
import '../sound/fluxer_sounds.dart';
import '../widgets/fluxer_hover_focus.dart';
import 'fluxer_theme_catalog.dart';
import 'fluxer_theme_colors.dart';
import 'fluxer_theme_mine.dart';
import 'fluxer_theme_options.dart';
import 'fluxer_themes.dart';

enum _Kind { basics, sections, section, pick, lock, unlock, locks, reset }

class _View {
  _View(this.kind, {this.section, this.option});

  final _Kind kind;
  final String? section;
  final String? option;

  /// La fila en la que se estaba.
  String? at;
}

class FluxerThemeCustomize extends StatefulWidget {
  const FluxerThemeCustomize({super.key, this.brand = false, this.locks = false, this.onRight, this.onOption, this.onTitle});

  final bool brand;

  /// Se abre en la lista de lo bloqueado.
  final bool locks;

  /// A la derecha del todo, con el mando.
  final VoidCallback? onRight;

  /// La opción en la que se está, para la vista previa.
  final ValueChanged<FluxerThemeOption?>? onOption;

  /// Ha cambiado el título de la pantalla.
  final ValueChanged<String>? onTitle;

  @override
  State<FluxerThemeCustomize> createState() => FluxerThemeCustomizeState();
}

class FluxerThemeCustomizeState extends State<FluxerThemeCustomize> {
  late final List<_View> _stack = [_View(widget.locks ? _Kind.locks : _Kind.basics)];
  final _nodes = <String, FocusNode>{};
  Timer? _tryTimer;
  bool _allThemes = false;
  bool _here = false;

  _View get _view => _stack.last;
  bool get _phone => PlatformDetection.useMobileUi;
  FluxerNames get _names => (s: FluxerStrings.of(context), l10n: AppLocalizations.of(context));

  @override
  void initState() {
    super.initState();
    unawaited(FluxerThemeCatalog.loadSaved());
    FluxerThemeCatalog.saved.addListener(_changed);
    if (widget.brand) _focusView();
  }

  @override
  void dispose() {
    _tryTimer?.cancel();
    FluxerThemeCatalog.saved.removeListener(_changed);
    // La pantalla se está quitando: el aviso, después.
    scheduleMicrotask(FluxerThemes.endTry);
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  FocusNode _node(String id) => _nodes[id] ??= FocusNode(debugLabel: 'fluxer_theme_$id');

  String title(FluxerNames n) => switch (_view.kind) {
        _Kind.basics => n.s.themeCustomize,
        _Kind.sections => n.s.themeMore,
        _Kind.section => FluxerThemeCatalog.sections.firstWhere((x) => x.id == _view.section).name(n.s),
        _Kind.pick => _option!.name(n),
        _Kind.lock || _Kind.unlock => n.s.themeLockTitle(_option!.name(n)),
        _Kind.locks => n.s.themeLocked,
        _Kind.reset => n.s.themeResetAsk,
      };

  FluxerThemeOption? get _option => _view.option == null ? null : FluxerThemeCatalog.all.where((o) => o.id == _view.option).firstOrNull;

  // ── Moverse ────────────────────────────────────────────────────────────────

  void _open(_View view) {
    _tryTimer?.cancel();
    setState(() => _stack.add(view));
    _entered();
  }

  /// Atrás dentro de la lista. Falso si ya se está al principio.
  bool back() {
    if (_stack.length == 1) return false;
    _tryTimer?.cancel();
    FluxerThemes.endTry();
    setState(_stack.removeLast);
    _entered();
    return true;
  }

  void _entered() {
    widget.onOption?.call(_option);
    widget.onTitle?.call(title(_names));
    _focusView();
  }

  /// El foco, a la fila en la que se estaba o a la elegida.
  void _focusView() {
    if (_phone) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node = _nodes[_view.at] ?? _nodes[_first];
      if (node?.context != null) node!.requestFocus();
    });
  }

  /// La fila con la que empieza cada lista, al dibujarla.
  String _first = '';

  void _focused(String id, {FluxerThemeOption? option, FluxerThemeValue? value}) {
    _view.at = id;
    if (value != null) {
      _tryTimer?.cancel();
      _tryTimer = Timer(const Duration(milliseconds: 180), () => _try(option!, value));
    } else if (option != null) {
      widget.onOption?.call(option);
      _describe(option);
    }
  }

  void _try(FluxerThemeOption option, FluxerThemeValue value) {
    if (!mounted) return;
    FluxerThemes.tryOut(changes: value.changes);
    if (option.id == FluxerThemeCatalog.sound.id) FluxerMenuSounds.moved();
  }

  /// En Ajustes, qué enseña la vista previa de al lado.
  void _describe(FluxerThemeOption option) {
    final preview = SettingsPreviewScope.maybeOf(context);
    if (preview == null) return;
    final n = _names;
    final key = switch (option.id) {
      'screensaver' => 'pref_screensaver_enabled',
      'loadingLogo' => UserPreferences.loadingAnimationSize.key,
      'palette' || 'accent' || 'selection' || 'glow' || 'radius' || 'borders' => UserPreferences.focusColor.key,
      final id => FluxerThemeOptions.prefs[id]?.key,
    };
    preview.focus(SettingsPreviewEntry(title: option.name(n), prefKey: SettingsPreviewController.sceneForKey(key) == null ? null : key, description: option.hint?.call(n.s) ?? n.s.themePreviewHint));
    if (option.id == 'progress') preview.showScene(SettingsPreviewScene.player);
  }

  Future<void> _choose(FluxerThemeOption option, FluxerThemeValue value) async {
    _tryTimer?.cancel();
    await option.choose(value);
    // Era el que ya había: no ha cambiado nada y seguiría la prueba.
    FluxerThemes.endTry();
    if (mounted && !_phone && _view.kind == _Kind.pick) back();
  }

  void _askLock(FluxerThemeOption option) {
    if (option.lock != null) return _open(_View(_Kind.unlock, option: option.id));
    _allThemes = false;
    _here = false;
    _open(_View(_Kind.lock, option: option.id));
  }

  // ── Dibujo ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: GetIt.instance<UserPreferences>(),
        builder: (context, _) {
          final look = FluxerThemes.look;
          if (look == null) return const SizedBox.shrink();
          final n = _names;
          _first = '';
          final rows = switch (_view.kind) {
            _Kind.basics => _basics(look, n),
            _Kind.sections => _sections(n),
            _Kind.section => _options(FluxerThemeCatalog.sections.firstWhere((x) => x.id == _view.section).options, look, n),
            _Kind.pick => _values(_option!, look, n),
            _Kind.lock => _lock(_option!, look, n),
            _Kind.unlock => _unlock(_option!, look, n),
            _Kind.locks => _locks(n),
            _Kind.reset => _reset(n),
          };
          final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: widget.brand ? 8 * _scale : 0, children: rows);
          return KeyedSubtree(
            key: ValueKey((_stack.length, _view.kind, _view.section, _view.option)),
            child: widget.brand
                ? FluxerSetupPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10 * _scale,
                      children: [_head(look, n), list],
                    ),
                  )
                : ListView(
                    padding: EdgeInsets.fromLTRB(8, 8, 8, (PlatformDetection.isTV ? 96 : 24) + MediaQuery.paddingOf(context).bottom),
                    children: rows,
                  ),
          );
        },
      );

  double get _scale => widget.brand ? FluxerSetupBrand.scaleOf(context) : 1;

  Color get _ink => widget.brand ? Colors.white : AppColorScheme.onSurface;
  Color get _soft => widget.brand ? FluxerSetupBrand.text : AppColorScheme.onSurface.withValues(alpha: 0.7);
  Color get _accent => widget.brand ? FluxerSetupBrand.accent : AppColorScheme.accent;

  TextStyle _style(double size, Color color, FontWeight weight) =>
      TextStyle(fontFamily: widget.brand ? fluxerSetupFont : null, color: color, fontSize: size * _scale, height: 1.25, fontWeight: weight);

  Widget _head(FluxerThemeLook look, FluxerNames n) {
    final option = _option;
    final hint = switch (_view.kind) {
      _Kind.pick => option!.hint?.call(n.s),
      _Kind.basics => FluxerThemes.isDynamic ? '${n.s.dynamicTheme} · ${look.theme.name}' : look.theme.name,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // En el móvil, al principio, ya lo dice la pantalla.
        if (!_phone || _view.kind != _Kind.basics) Text(title(n), style: _style(_phone ? 18 : 22, _ink, FontWeight.w800)),
        if (hint != null) Text(hint, style: _style(_phone ? 13 : 15, _soft, FontWeight.w500)),
      ],
    );
  }

  /// Un nombre para la fila, y si es la primera, donde empieza el foco.
  String _id(String id, {bool selected = false}) {
    if (_first.isEmpty || selected) _first = id;
    return id;
  }

  List<Widget> _basics(FluxerThemeLook look, FluxerNames n) {
    final locks = _lockGroups().length;
    return [
      ..._options(FluxerThemeCatalog.basics, look, n),
      _row(_id('more'), title: n.s.themeMore, text: n.s.themeMoreHint, icon: Icons.tune_rounded, onTap: () => _open(_View(_Kind.sections))),
      if (locks > 0) _row(_id('locks'), title: '${n.s.themeLocked} ($locks)', icon: Icons.lock_outline_rounded, onTap: () => _open(_View(_Kind.locks))),
      if (FluxerThemes.hasChanges) _row(_id('reset'), title: n.s.themeReset, text: n.s.themeResetHint, icon: Icons.restart_alt_rounded, onTap: () => _open(_View(_Kind.reset))),
    ];
  }

  List<Widget> _sections(FluxerNames n) => [
        for (final section in FluxerThemeCatalog.sections)
          _row(
            _id('section_${section.id}'),
            title: section.name(n.s),
            text: section.hint(n.s),
            onTap: () => _open(_View(_Kind.section, section: section.id)),
          ),
      ];

  List<Widget> _options(List<FluxerThemeOption> options, FluxerThemeLook look, FluxerNames n) => [
        for (final option in options)
          if (option.lock case final lock)
            _row(
              _id('option_${option.id}'),
              title: option.name(n),
              text: [
                option.valueName(look, n),
                if (lock != null) n.s.themeLockedWhere(allThemes: lock.allThemes, here: lock.here) else if (option.isChanged) n.s.themeChanged,
              ].join(' · '),
              colors: _swatch(option, look, n),
              option: option,
              onTap: () => _open(_View(_Kind.pick, option: option.id)),
              side: _LockButton(
                key: ValueKey('lock_${option.id}'),
                focusNode: _node('lock_${option.id}'),
                locked: lock != null,
                label: lock == null ? n.s.themeLockTitle(option.name(n)) : n.s.themeUnlock,
                ink: _ink,
                accent: _accent,
                scale: _scale,
                onFocus: () => _focused('lock_${option.id}', option: option),
                onTap: () => _askLock(option),
                onRight: widget.onRight,
              ),
            ),
      ];

  List<Color> _swatch(FluxerThemeOption option, FluxerThemeLook look, FluxerNames n) {
    final value = option.valueIn(look, n);
    if (value != null) return value.colors;
    return [for (final v in option.current(look).values) ?FluxerThemeColors.decode(v)];
  }

  List<Widget> _values(FluxerThemeOption option, FluxerThemeLook look, FluxerNames n) {
    final current = option.valueIn(look, n);
    final locked = option.lock != null;
    final own = FluxerThemeValue(option.undoChanges, n.s.themeAsComes);
    return [
      if (option.isChanged && !locked) _value('value_own', option, own, false),
      for (final (i, value) in option.values(n).indexed) ...[
        if (value.group case final group?)
          Padding(
            padding: EdgeInsets.fromLTRB(widget.brand ? 2 : 16, 10 * _scale, 8, 4 * _scale),
            child: Text(group, style: _style(_phone ? 13 : 15, _accent, FontWeight.w800)),
          ),
        _value('value_$i', option, value, current != null && value.label == current.label && value.changes.toString() == current.changes.toString()),
      ],
    ];
  }

  Widget _value(String id, FluxerThemeOption option, FluxerThemeValue value, bool selected) => _row(
        _id(id, selected: selected),
        title: value.label,
        colors: value.colors,
        selected: selected,
        value: value,
        option: option,
        onTap: () => unawaited(_choose(option, value)),
      );

  // ── Bloquear ───────────────────────────────────────────────────────────────

  Widget _text(String text, {bool strong = false, Color? color}) => Padding(
        padding: EdgeInsets.fromLTRB(widget.brand ? 2 : 16, 6 * _scale, widget.brand ? 2 : 16, 6 * _scale),
        child: Text(text, style: _style(_phone ? 14 : 16, color ?? (strong ? _ink : _soft), strong ? FontWeight.w800 : FontWeight.w500)),
      );

  List<Widget> _lock(FluxerThemeOption option, FluxerThemeLook look, FluxerNames n) {
    Widget choice(String id, String title, bool selected, VoidCallback pick) => _row(_id(id), title: title, selected: selected, mark: true, onTap: () => setState(pick));
    final value = option.valueName(look, n);
    return [
      _text(n.s.themeLockText(value)),
      _text(n.s.themeLockWhen, strong: true),
      choice('when_this', n.s.themeLockOnly(look.theme.name), !_allThemes, () => _allThemes = false),
      choice('when_all', n.s.themeLockAll, _allThemes, () => _allThemes = true),
      _text(n.s.themeLockPlace, strong: true),
      choice('where_all', n.s.themeLockEverywhere, !_here, () => _here = false),
      choice('where_here', n.s.themeLockHere, _here, () => _here = true),
      if (_allThemes && option.isSeasonal) _text(n.s.themeLockWarning(value, look.theme.name), color: const Color(0xFFFFC24B)),
      _row(_id('do_lock'), title: n.s.themeLockDo, icon: Icons.lock_outline_rounded, onTap: () => unawaited(_doLock(option))),
      _row(_id('cancel'), title: n.s.cancel, icon: Icons.close_rounded, onTap: back),
    ];
  }

  Future<void> _doLock(FluxerThemeOption option) async {
    await option.setLock(allThemes: _allThemes, here: _here);
    if (mounted) back();
  }

  List<Widget> _unlock(FluxerThemeOption option, FluxerThemeLook look, FluxerNames n) => [
        if (option.lock case final lock?) _text(n.s.themeUnlockText(option.valueName(look, n), n.s.themeLockedWhere(allThemes: lock.allThemes, here: lock.here))),
        _row(_id('unlock'), title: n.s.themeUnlock, icon: Icons.lock_open_rounded, onTap: () => unawaited(option.unlock().whenComplete(back))),
        _row(_id('cancel'), title: n.s.themeUnlockNo, icon: Icons.close_rounded, onTap: back),
      ];

  /// Una opción puede guardar varias cosas (las tres esquinas): van juntas.
  Map<(String, String, bool), List<FluxerThemeLock>> _lockGroups() {
    final groups = <(String, String, bool), List<FluxerThemeLock>>{};
    for (final lock in FluxerThemes.locks) {
      (groups[(FluxerThemeCatalog.ofKey(lock.key)?.id ?? lock.key, lock.theme, lock.here)] ??= []).add(lock);
    }
    return groups;
  }

  List<Widget> _locks(FluxerNames n) {
    final groups = _lockGroups();
    if (groups.isEmpty) return [_text(n.s.themeNoLocks)];
    return [
      _text(n.s.themeLocksHint),
      for (final MapEntry(key: (id, theme, here), value: locks) in groups.entries)
        if (FluxerThemeCatalog.ofKey(id) case final option)
          _row(
            _id('locked_$id$theme$here'),
            title: option?.name(n) ?? id,
            text: [
              ?option?.values(n).where((v) => locks.every((l) => v.changes[l.key] == l.value)).firstOrNull?.label,
              theme.isEmpty ? n.s.themeLockAll : n.s.themeLockOnly(FluxerThemes.all.where((t) => t.id == theme).firstOrNull?.name ?? theme),
              if (here) n.s.themeLockHere,
            ].join(' · '),
            icon: Icons.lock_open_rounded,
            onTap: () async {
              for (final lock in locks) {
                await FluxerThemes.unlock(lock);
              }
              if (!mounted) return;
              _view.at = null;
              _focusView();
            },
          ),
    ];
  }

  List<Widget> _reset(FluxerNames n) => [
        _text(n.s.themeResetHint),
        _row(_id('do_reset'), title: n.s.themeReset, icon: Icons.restart_alt_rounded, onTap: () async {
          await FluxerThemes.reset();
          if (!mounted) return;
          _stack[_stack.length - 2].at = null;
          back();
        }),
        _row(_id('cancel'), title: n.s.cancel, icon: Icons.close_rounded, onTap: back),
      ];

  // ── Una fila ───────────────────────────────────────────────────────────────

  Widget _row(
    String id, {
    required String title,
    String? text,
    IconData? icon,
    List<Color> colors = const [],
    bool selected = false,
    bool mark = false,
    FluxerThemeOption? option,
    FluxerThemeValue? value,
    Widget? side,
    required VoidCallback onTap,
  }) {
    final row = _Row(
      key: ValueKey(id),
      brand: widget.brand,
      scale: _scale,
      focusNode: _node(id),
      title: title,
      text: text,
      icon: icon,
      colors: colors,
      selected: selected,
      mark: mark || value != null,
      onFocus: () => _focused(id, option: option, value: value),
      onRight: side == null ? widget.onRight : null,
      onTap: onTap,
    );
    if (side == null) return row;
    return Row(spacing: 6 * _scale, children: [Expanded(child: row), side]);
  }
}

/// La muestra de un color, o de dos.
class FluxerThemeSwatch extends StatelessWidget {
  const FluxerThemeSwatch(this.colors, {super.key, this.size = 26});

  final List<Color> colors;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0x80FFFFFF), width: 1.5),
          color: colors.length == 1 ? colors.first : null,
          gradient: colors.length < 2
              ? null
              : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, stops: const [0.5, 0.5], colors: [colors[0], colors[1]]),
        ),
      );
}

class _Row extends StatefulWidget {
  const _Row({
    super.key,
    required this.brand,
    required this.scale,
    required this.focusNode,
    required this.title,
    this.text,
    this.icon,
    this.colors = const [],
    required this.selected,
    required this.mark,
    required this.onFocus,
    this.onRight,
    required this.onTap,
  });

  final bool brand;
  final double scale;
  final FocusNode focusNode;
  final String title;
  final String? text;
  final IconData? icon;
  final List<Color> colors;
  final bool selected;

  /// Es una opción que se marca, no una que abre otra pantalla.
  final bool mark;
  final VoidCallback onFocus;
  final VoidCallback? onRight;
  final VoidCallback onTap;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final brand = widget.brand;
    final scale = widget.scale;
    final phone = PlatformDetection.useMobileUi;
    final inverted = !brand && _focused && settingsTileInvertsOnFocus;
    final ink = brand ? Colors.white : (inverted ? Colors.black87 : AppColorScheme.onSurface);
    final soft = brand ? FluxerSetupBrand.text : ink.withValues(alpha: 0.7);
    final accent = brand ? FluxerSetupBrand.accent : AppColorScheme.accent;
    final font = brand ? fluxerSetupFont : null;
    final trailing = widget.mark
        ? Icon(widget.selected ? Icons.check_circle : Icons.circle_outlined, color: widget.selected ? (inverted ? ink : accent) : soft, size: 24 * scale)
        : Icon(widget.icon ?? Icons.chevron_right_rounded, color: soft, size: 24 * scale);
    return Semantics(
      button: true,
      selected: widget.mark ? widget.selected : null,
      child: FluxerHoverFocus(
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, event) {
            if (widget.onRight == null || !event.logicalKey.isRightKey || event is! KeyDownEvent) return KeyEventResult.ignored;
            widget.onRight!();
            return KeyEventResult.handled;
          },
          child: InkWell(
            focusNode: widget.focusNode,
            borderRadius: BorderRadius.circular(12 * scale),
            focusColor: Colors.transparent,
            hoverColor: Colors.transparent,
            onFocusChange: (value) {
              setState(() => _focused = value);
              if (!value) return;
              widget.onFocus();
              if (FluxerHoverFocus.changing) return;
              unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
            },
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 130),
              constraints: BoxConstraints(minHeight: (phone ? 50 : 52) * scale),
              padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 7 * scale),
              decoration: BoxDecoration(
                color: brand ? (widget.selected ? const Color(0xFF0A2476) : const Color(0xFF0B1530)) : (inverted ? AppColorScheme.onSurface : null),
                borderRadius: BorderRadius.circular(12 * scale),
                border: Border.all(
                  color: _focused ? (inverted ? Colors.transparent : accent) : (brand ? const Color(0xFF2C3A62) : Colors.transparent),
                  width: 2,
                ),
                boxShadow: [if (brand && _focused) BoxShadow(color: accent.withValues(alpha: 0.4), blurRadius: 12)],
              ),
              child: Row(
                spacing: 10 * scale,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: TextStyle(fontFamily: font, color: ink, fontSize: (phone ? 15 : (brand ? 17 : 14)) * scale, height: 1.2, fontWeight: FontWeight.w700)),
                        if (widget.text case final text? when text.isNotEmpty)
                          Text(text, style: TextStyle(fontFamily: font, color: soft, fontSize: (phone ? 13 : (brand ? 14 : 12)) * scale, height: 1.25, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ),
                  if (widget.colors.isNotEmpty) FluxerThemeSwatch(widget.colors, size: 26 * scale),
                  trailing,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El candado de una opción, a su derecha.
class _LockButton extends StatefulWidget {
  const _LockButton({
    super.key,
    required this.focusNode,
    required this.locked,
    required this.label,
    required this.ink,
    required this.accent,
    required this.scale,
    required this.onFocus,
    required this.onTap,
    this.onRight,
  });

  final FocusNode focusNode;
  final bool locked;
  final String label;
  final Color ink;
  final Color accent;
  final double scale;
  final VoidCallback onFocus;
  final VoidCallback onTap;
  final VoidCallback? onRight;

  @override
  State<_LockButton> createState() => _LockButtonState();
}

class _LockButtonState extends State<_LockButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        child: FluxerHoverFocus(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, event) {
              if (widget.onRight == null || !event.logicalKey.isRightKey || event is! KeyDownEvent) return KeyEventResult.ignored;
              widget.onRight!();
              return KeyEventResult.handled;
            },
            child: InkWell(
              focusNode: widget.focusNode,
              customBorder: const CircleBorder(),
              focusColor: Colors.transparent,
              onFocusChange: (value) {
                setState(() => _focused = value);
                if (value) widget.onFocus();
              },
              onTap: widget.onTap,
              child: Container(
                width: 46 * widget.scale,
                height: 46 * widget.scale,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _focused ? widget.accent : Colors.transparent, width: 2),
                ),
                child: Icon(
                  widget.locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                  size: 21 * widget.scale,
                  color: widget.locked ? widget.accent : widget.ink.withValues(alpha: _focused ? 0.95 : 0.45),
                ),
              ),
            ),
          ),
        ),
      );
}
