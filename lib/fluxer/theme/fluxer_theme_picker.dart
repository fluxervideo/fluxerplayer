// FluxerPlayer: el paso del tema en el asistente del principio: los temas
// Fluxer y, al lado (en el móvil, encima), cómo queda el inicio. De aquí se
// entra a personalizarlo. Salir sin elegir no cambia nada.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../setup/fluxer_setup_phone.dart';
import '../setup/fluxer_setup_welcome.dart';
import '../widgets/fluxer_hover_focus.dart';
import 'fluxer_theme_customize.dart';
import 'fluxer_theme_preview.dart';
import 'fluxer_themes.dart';

typedef _Choice = ({String id, String name, String description, ThemeSpec spec});

class FluxerThemePickerScreen extends StatefulWidget {
  const FluxerThemePickerScreen({super.key, required this.timeline, required this.onDone, required this.onBack});

  /// Los pasos del asistente, arriba.
  final Widget timeline;

  /// Seguir, con el tema ya puesto si se ha elegido.
  final VoidCallback onDone;
  final VoidCallback onBack;

  @override
  State<FluxerThemePickerScreen> createState() => _FluxerThemePickerScreenState();
}

class _FluxerThemePickerScreenState extends State<FluxerThemePickerScreen> {
  final _useFocus = FocusNode(debugLabel: 'fluxer_theme_use');
  final _continueFocus = FocusNode(debugLabel: 'fluxer_theme_continue');
  final _customize = GlobalKey<FluxerThemeCustomizeState>();
  late String _selected = FluxerThemes.choice;
  bool _customizing = false;
  bool _busy = false;
  FluxerThemeScene _scene = FluxerThemeScene.home;

  /// El que se enseña: el enfocado o, en el móvil, el pulsado.
  String? _peek;
  Timer? _peekTimer;

  @override
  void initState() {
    super.initState();
    unawaited(FluxerThemes.refresh().then((_) {
      if (mounted) setState(() {});
    }));
  }

  @override
  void dispose() {
    _peekTimer?.cancel();
    scheduleMicrotask(FluxerThemes.endTry);
    _useFocus.dispose();
    _continueFocus.dispose();
    super.dispose();
  }

  bool get _phone => PlatformDetection.useMobileUi;

  List<_Choice> _choices(FluxerStrings s) => [
        if (FluxerThemes.today case final today?)
          (id: FluxerThemes.dynamicId, name: s.dynamicTheme, description: s.dynamicThemeHint(today.name), spec: today.spec),
        for (final theme in FluxerThemes.selectable) (id: theme.id, name: theme.name, description: theme.description, spec: theme.spec),
      ];

  /// Al pasar deprisa por varios, solo se dibuja donde se para.
  void _focus(_Choice choice) {
    if (_phone || _busy) return;
    _peekTimer?.cancel();
    _peekTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted && !_busy) _show(choice.id);
    });
  }

  void _show(String id) {
    if (_peek == id) return;
    setState(() => _peek = id);
    id == FluxerThemes.choice ? FluxerThemes.endTry() : FluxerThemes.tryOut(choice: id);
  }

  void _tap(_Choice choice) {
    if (_busy) return;
    _peekTimer?.cancel();
    _show(choice.id);
    setState(() => _selected = choice.id);
    if (!_phone) _useFocus.requestFocus();
  }

  /// Pone el marcado.
  Future<void> _use() async {
    _peekTimer?.cancel();
    setState(() => _busy = true);
    if (_selected != FluxerThemes.choice || FluxerThemes.look == null) await FluxerThemes.choose(_selected);
    FluxerThemes.endTry();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _useAndGo() async {
    await _use();
    if (mounted) widget.onDone();
  }

  Future<void> _openCustomize() async {
    await _use();
    if (!mounted) return;
    setState(() {
      _customizing = true;
      _scene = FluxerThemeScene.home;
    });
  }

  void _skip() {
    _peekTimer?.cancel();
    FluxerThemes.endTry();
    widget.onDone();
  }

  void _back() {
    if (_busy) return;
    if (_customizing) {
      if (_customize.currentState?.back() ?? false) return;
      setState(() {
        _customizing = false;
        _peek = _selected;
      });
      return;
    }
    _peekTimer?.cancel();
    FluxerThemes.endTry();
    widget.onBack();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: FocusScope(
          key: ValueKey(_customizing),
          autofocus: true,
          child: _customizing ? _customizePage(FluxerStrings.of(context)) : _pickPage(FluxerStrings.of(context)),
        ),
      );

  // ── Personalizar ───────────────────────────────────────────────────────────

  Widget _customizePage(FluxerStrings s) {
    final list = FluxerThemeCustomize(
      key: _customize,
      brand: true,
      onRight: _continueFocus.requestFocus,
      onOption: (option) {
        final scene = FluxerThemePreview.sceneOf(option?.id);
        if (scene != _scene) setState(() => _scene = scene);
      },
    );
    final preview = FluxerThemePreview(scene: _scene);
    if (_phone) {
      return FluxerSetupPhoneStep(
        timeline: widget.timeline,
        title: s.themeCustomize,
        body: LayoutBuilder(
          builder: (context, box) => Column(
            spacing: 12,
            children: [
              ConstrainedBox(constraints: BoxConstraints(maxHeight: box.maxHeight * 0.4), child: preview),
              Expanded(child: list),
            ],
          ),
        ),
        useLabel: s.setupContinue,
        onUse: widget.onDone,
        onSkip: null,
        skippable: false,
        onBack: _back,
      );
    }
    return FluxerSetupBrandPage(
      timeline: widget.timeline,
      builder: (context, scale, pad) => Column(
        children: [
          SizedBox(height: 16 * scale),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: pad * 0.85),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 24 * scale,
                children: [Expanded(flex: 38, child: list), Expanded(flex: 62, child: Center(child: preview))],
              ),
            ),
          ),
          FluxerSetupFooter(
            buttons: [
              FluxerSetupTextButton(label: s.back, onPressed: _back),
              FluxerSetupTextButton(label: s.setupContinue, filled: true, focusNode: _continueFocus, onPressed: widget.onDone),
            ],
          ),
        ],
      ),
    );
  }

  // ── Elegir ─────────────────────────────────────────────────────────────────

  Widget _pickPage(FluxerStrings s) {
    final choices = _choices(s);
    if (choices.isEmpty) return const ColoredBox(color: Color(0xFF00020F));
    _Choice? byId(String? id) => choices.where((c) => c.id == id).firstOrNull;
    final selected = byId(_selected) ?? choices.first;
    final shown = byId(_peek) ?? selected;
    if (_phone) {
      return FluxerSetupPhoneStep(
        timeline: widget.timeline,
        title: s.pickThemeTitle,
        preview: const FluxerThemePreview(),
        name: selected.name,
        description: selected.description,
        picker: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            FluxerSetupDropdown<String>(
              label: s.pickThemeTitle,
              value: selected.id,
              items: [for (final c in choices) (c.id, c.name)],
              onChanged: (id) {
                if (byId(id) case final choice?) _tap(choice);
              },
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => unawaited(_openCustomize()),
              icon: const Icon(Icons.tune_rounded, size: 20),
              label: Text(s.themeCustomize),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(46),
                side: const BorderSide(color: Color(0xFF3A4A75), width: 2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                textStyle: const TextStyle(fontFamily: fluxerSetupFont, fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        useLabel: s.useTheme(selected.name),
        onUse: _busy ? null : () => unawaited(_useAndGo()),
        onSkip: _busy ? null : _skip,
        onBack: _busy ? null : _back,
      );
    }
    return FluxerSetupBrandPage(
      timeline: widget.timeline,
      builder: (context, scale, pad) => Column(
        children: [
          SizedBox(height: 14 * scale),
          Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: FluxerSetupTitle(s.pickThemeTitle, pick: true)),
          SizedBox(height: 12 * scale),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: pad * 0.85),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 24 * scale,
                children: [
                  Expanded(flex: 43, child: _list(choices, selected, scale)),
                  Expanded(
                    flex: 57,
                    child: FluxerSetupDetail(name: shown.name, description: shown.description, preview: const FluxerThemePreview()),
                  ),
                ],
              ),
            ),
          ),
          FluxerSetupFooter(
            buttons: [
              FluxerSetupTextButton(label: s.back, onPressed: _busy ? null : _back),
              FluxerSetupTextButton(label: s.skipKeepDefault, onPressed: _busy ? null : _skip),
              FluxerSetupTextButton(label: s.themeCustomize, onPressed: _busy ? null : () => unawaited(_openCustomize())),
              FluxerSetupTextButton(label: s.useTheme(selected.name), filled: true, focusNode: _useFocus, onPressed: _busy ? null : () => unawaited(_useAndGo())),
            ],
          ),
        ],
      ),
    );
  }

  /// Todas las tarjetas a la vez, son pocas: así el foco encuentra la puesta.
  Widget _list(List<_Choice> list, _Choice selected, double scale) {
    const columns = 2;
    final gap = 14 * scale;
    return FluxerSetupPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          for (var i = 0; i < list.length; i += columns)
            Row(
              spacing: gap,
              children: [
                for (var k = i; k < i + columns; k++)
                  Expanded(
                    child: k >= list.length
                        ? const SizedBox()
                        : _ThemeCard(
                            key: ValueKey(list[k].id),
                            spec: list[k].spec,
                            name: list[k].name,
                            selected: list[k].id == selected.id,
                            autofocus: list[k].id == selected.id,
                            scale: scale,
                            onFocus: () => _focus(list[k]),
                            onTap: () => _tap(list[k]),
                          ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
class _ThemeCard extends StatefulWidget {
  const _ThemeCard({
    super.key,
    required this.spec,
    required this.name,
    required this.selected,
    required this.autofocus,
    required this.scale,
    required this.onFocus,
    required this.onTap,
  });

  final ThemeSpec spec;
  final String name;

  final bool selected;
  final bool autofocus;
  final double scale;
  final VoidCallback onFocus;
  final VoidCallback onTap;

  @override
  State<_ThemeCard> createState() => _ThemeCardState();
}

class _ThemeCardState extends State<_ThemeCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.spec.colors;
    final scale = widget.scale;
    final phone = PlatformDetection.useMobileUi;
    final glow = _focused || (phone && widget.selected);
    return Semantics(
      button: true,
      selected: widget.selected,
      child: FluxerHoverFocus(
        child: InkWell(
          autofocus: widget.autofocus,
          borderRadius: BorderRadius.circular(12 * scale),
          onFocusChange: (f) {
            setState(() => _focused = f);
            if (!f) return;
            widget.onFocus();
            if (FluxerHoverFocus.changing) return;
            unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
          },
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: EdgeInsets.all(6 * scale),
            decoration: BoxDecoration(
              color: widget.selected ? const Color(0xFF0A2476) : const Color(0xFF0B1530),
              borderRadius: BorderRadius.circular(12 * scale),
              border: Border.all(
                color: glow
                    ? FluxerSetupBrand.accent
                    : widget.selected
                        ? FluxerSetupBrand.accent.withValues(alpha: 0.55)
                        : const Color(0xFF2C3A62),
                width: glow ? 3 : 2,
              ),
              boxShadow: [BoxShadow(color: FluxerSetupBrand.accent.withValues(alpha: glow ? 0.45 : 0), blurRadius: 12)],
            ),
            child: Column(
              children: [
                AspectRatio(
                  aspectRatio: 1.55,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _MiniPreview(c, widget.spec.borders),
                    ],
                  ),
                ),
                SizedBox(height: 5 * scale),
                SizedBox(
                  height: 22 * scale,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: fluxerSetupFont, color: Colors.white, fontSize: (phone ? 14 : 15) * scale, fontWeight: FontWeight.w500),
                        ),
                      ),
                      if (widget.selected) Icon(Icons.check_circle, color: FluxerSetupBrand.accent, size: 20 * scale),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Un inicio en miniatura con los colores del tema: barra, una imagen grande,
/// pósteres y el botón principal.
class _MiniPreview extends StatelessWidget {
  const _MiniPreview(this.c, this.b);

  final ThemeColorTokens c;
  final ThemeBorderTokens b;

  @override
  Widget build(BuildContext context) {
    Widget poster(bool focused) => Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(4),
              border: focused ? Border.all(color: b.focusBorder.color, width: 1.5) : null,
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(height: 5, color: c.accent.withValues(alpha: 0.85)),
            ),
          ),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: c.background,
        child: Row(
          children: [
            Container(
              width: 22,
              color: c.surface,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  for (var i = 0; i < 4; i++)
                    Container(
                      width: 10,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: BoxDecoration(
                        color: i == 0 ? c.accent : c.onSurface.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Container(
                        decoration: BoxDecoration(color: c.surfaceVariant, borderRadius: BorderRadius.circular(5)),
                        padding: const EdgeInsets.all(6),
                        alignment: Alignment.bottomLeft,
                        child: Container(
                          width: 34,
                          height: 10,
                          decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(999)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(width: 40, height: 4, color: c.onBackground.withValues(alpha: 0.8)),
                    const SizedBox(height: 4),
                    Expanded(
                      flex: 4,
                      child: Row(children: [poster(true), poster(false), poster(false), poster(false)]),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
