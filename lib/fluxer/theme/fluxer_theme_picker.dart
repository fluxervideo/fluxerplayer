// FluxerPlayer: elegir tema, desde Ajustes o como un paso del asistente del
// principio. Los temas Fluxer, los guardados y los demás, y al lado (en el
// móvil, encima) cómo queda el inicio. Salir sin elegir no cambia nada.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/services/plugin_sync_service.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/setup/setup_wizard_gate.dart';
import '../../ui/screens/setup/setup_wizard_previews.dart';
import '../../ui/screens/settings/theme_pick.dart';
import '../../ui/theme/app_theme_controller.dart';
import '../../ui/widgets/seasonal/seasonal_effects.dart';
import '../../ui/widgets/settings/settings_preview_scope.dart';
import '../../util/device_performance.dart';
import '../../util/platform_detection.dart';
import '../fluxer_locks.dart';
import '../fluxer_strings.dart';
import '../fluxer_sync.dart';
import '../hub/fluxer_hub_client.dart';
import '../setup/fluxer_setup_phone.dart';
import '../setup/fluxer_setup_welcome.dart';
import '../widgets/fluxer_hover_focus.dart';
import 'fluxer_saved_themes.dart';
import 'fluxer_themes.dart';
import 'fluxer_themes_section.dart';

const String fluxerThemePickerPath = '/fluxer-theme';

final GoRoute fluxerThemePickerRoute = GoRoute(
  path: fluxerThemePickerPath,
  builder: (context, state) => const FluxerThemePickerScreen(),
);

/// El nombre de un tema como sale en Ajustes.
String fluxerThemeName(AppLocalizations l10n, ThemeSpec spec) => switch (spec.id) {
      ThemeRegistry.moonfinId => l10n.themeMoonfin,
      ThemeRegistry.neonPulseId => l10n.themeNeonPulse,
      ThemeRegistry.glassId => l10n.themeGlass,
      ThemeRegistry.eightbitHeroId => l10n.theme8BitHero,
      ThemeRegistry.fluxerId when FluxerThemes.hasAny => FluxerStrings.forLanguage(l10n.localeName).basicFluxerTheme,
      _ => spec.displayName,
    };

class FluxerThemePickerScreen extends StatefulWidget {
  const FluxerThemePickerScreen({super.key, this.timeline, this.propose = false, this.onDone, this.onBack});

  /// Los pasos del asistente, arriba.
  final Widget? timeline;

  /// La primera vez, a quien no tiene un tema Fluxer se le marca el primero.
  /// Si no, sale marcado el que tiene.
  final bool propose;

  /// En el asistente: seguir (con el tema ya puesto, si se ha elegido) y
  /// volver al paso anterior. Sin ellos, al salir se va al inicio.
  /// Cierto: ha elegido un tema Fluxer tal como viene, no hay más que preguntar.
  final ValueChanged<bool>? onDone;
  final VoidCallback? onBack;

  @override
  State<FluxerThemePickerScreen> createState() => _FluxerThemePickerScreenState();
}

/// Una tarjeta: un tema de la app o uno guardado por el usuario (con su nombre,
/// sobre un tema de la app).
class _Choice {
  const _Choice(this.key, this.spec, {this.saved, this.fluxer, this.name});

  final String key;
  final ThemeSpec spec;
  final Map<String, dynamic>? saved;

  /// El tema Fluxer (o el dinámico) y su nombre.
  final String? fluxer;
  final String? name;

  /// Los ajustes que trae para este aparato, además de los colores.
  Map<Preference<dynamic>, Object> settings() {
    if (!GetIt.instance.isRegistered<PluginSyncService>()) return const {};
    final sync = GetIt.instance<PluginSyncService>();
    final saved = this.saved;
    final found = fluxer != null
        ? FluxerThemes.byChoice(fluxer!)?.settings(sync) ?? const {}
        : saved == null
            ? sync.fluxerReadTheme(spec.layout, const {})
            : saved['device_profile'] == sync.currentDeviceProfile && saved['layout'] is Map
                ? sync.fluxerReadTheme((saved['layout'] as Map).cast<String, dynamic>(), const {})
                : const <Preference<dynamic>, Object>{};
    return {
      for (final e in found.entries)
        if (!fluxerIsLocked(e.key.key)) e.key: e.value,
    };
  }
}

/// Lo que dibuja la vista previa en lugar de los ajustes guardados.
class _PreviewValues extends SettingsPreviewController {
  Map<String, Object> _values = const {};

  void show(Map<Preference<dynamic>, Object> values) {
    _values = {for (final e in values.entries) e.key.key: e.value};
    notifyListeners();
  }

  @override
  bool isTrying(String prefKey) => _values.containsKey(prefKey);

  @override
  Object? tryingValue(String prefKey) => _values[prefKey];
}

class _FluxerThemePickerScreenState extends State<FluxerThemePickerScreen> {
  final _useFocus = FocusNode(debugLabel: 'fluxer_theme_use');
  late final String _current;
  late String _selected;
  late final List<ThemeSpec> _themes;
  List<_Choice> _saved = const [];
  AppThemeController? _controller;
  bool _busy = false;
  final _values = _PreviewValues();

  /// El que se enseña: el enfocado o, en el móvil, el pulsado.
  String? _peek;
  Timer? _peekTimer;

  /// En el asistente, ya ha cambiado lo propuesto.
  bool _picked = false;
  @override
  void initState() {
    super.initState();
    // Los títulos de la vista previa; en el asistente ya se han pedido.
    if (widget.timeline == null) unawaited(SetupPreviewData.ensureLoaded());
    _themes = ThemeRegistry.availableThemes.values.toList()
      ..sort((a, b) => _rank(a.id).compareTo(_rank(b.id)));
    if (fluxerAppearanceOnlySync) unawaited(_loadSaved());
    unawaited(FluxerThemes.refresh().then((_) {
      if (mounted) setState(_settings.clear);
    }));
  }

  List<_Choice> _fluxer(FluxerStrings s) => [
        if (FluxerThemes.today case final today?)
          _Choice('fluxer:${FluxerThemes.dynamicId}', today.spec, fluxer: FluxerThemes.dynamicId, name: s.dynamicTheme),
        for (final theme in FluxerThemes.selectable) _Choice('fluxer:${theme.id}', theme.spec, fluxer: theme.id, name: theme.name),
      ];

  /// Los temas guardados en el Hub van primero.
  Future<void> _loadSaved() async {
    final list = await FluxerHubClient.instance.playerThemes();
    if (!mounted || list == null) return;
    setState(() {
      _saved = [
        for (final t in list)
          if (ThemeRegistry.availableThemes[t['theme_id']] case final spec?) _Choice('saved:${t['id']}', spec, saved: t),
      ];
    });
  }

  List<_Choice> get _others => [
        ..._saved,
        for (final spec in _themes)
          if (!FluxerThemes.owns(spec.id)) _Choice(spec.id, spec),
      ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    _controller = AppThemeScope.of(context);
    _current = switch (FluxerThemes.active) {
      null => _controller!.pickedThemeId,
      final active => 'fluxer:${FluxerThemes.isDynamic ? FluxerThemes.dynamicId : active.id}',
    };
    _selected = _current;
  }

  @override
  void dispose() {
    _peekTimer?.cancel();
    _controller?.endPreview();
    _values.dispose();
    _useFocus.dispose();
    super.dispose();
  }

  static int _rank(String id) => switch (id) {
        ThemeRegistry.fluxerId => 0,
        ThemeRegistry.moonfinId => 1,
        ThemeRegistry.neonPulseId => 2,
        ThemeRegistry.glassId => 3,
        ThemeRegistry.eightbitHeroId => 4,
        _ => 5,
      };

  /// Lo que trae cada uno, para no leerlo otra vez al dibujar.
  final _settings = <String, Map<Preference<dynamic>, Object>>{};
  Map<Preference<dynamic>, Object> _settingsOf(_Choice c) => _settings[c.key] ??= c.settings();

  /// Al pasar deprisa por varios, solo se dibuja donde se para.
  void _focus(_Choice choice) {
    if (_phone || _busy) return;
    _peekTimer?.cancel();
    _peekTimer = Timer(const Duration(milliseconds: 160), () {
      if (mounted && !_busy) _show(choice);
    });
  }

  void _show(_Choice choice) {
    if (_peek == choice.key) return;
    setState(() => _peek = choice.key);
    _values.show(choice.fluxer == null ? {...FluxerThemes.ownInstead(), ..._settingsOf(choice)} : _settingsOf(choice));
    if (choice.key == _current) {
      _controller?.endPreview();
    } else {
      _controller?.preview(choice.spec);
    }
  }

  Future<void> _tap(_Choice choice) async {
    if (_busy) return;
    _picked = true;
    _peekTimer?.cancel();
    _show(choice);
    setState(() => _selected = choice.key);
    if (widget.onDone == null) {
      _useFocus.requestFocus();
      return;
    }
    // En el asistente, elegirlo ya es aceptarlo; en el móvil, después de verlo.
    if (_phone) {
      setState(() => _busy = true);
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      if (!mounted) return;
      _busy = false;
    }
    await _finish(apply: true);
  }

  bool get _phone => PlatformDetection.useMobileUi;

  void _back() {
    final back = widget.onBack;
    if (back == null) {
      unawaited(_finish(apply: false));
    } else if (!_busy) {
      _controller?.endPreview();
      back();
    }
  }

  /// Con [customize], después del tema van las preguntas del asistente de
  /// Moonfin (barra, filas, ficha), partiendo de lo que trae el tema.
  Future<void> _finish({required bool apply, bool customize = false}) async {
    if (_busy) return;
    _peekTimer?.cancel();
    setState(() => _busy = true);
    final chosen = [..._fluxer(FluxerStrings.of(context)), ..._others].where((c) => c.key == _selected).firstOrNull;
    final fluxer = apply ? chosen?.fluxer : null;
    var asIs = false;
    if (fluxer != null && widget.onDone != null) {
      final own = await fluxerAskCustomizeTheme(context, chosen!.name!);
      if (!mounted) return;
      if (own == null) {
        setState(() => _busy = false);
        return;
      }
      asIs = !own;
    }
    _controller?.endPreview();
    final saved = chosen?.saved;
    if (fluxer != null) {
      // El que ya tenía, para personalizarlo: con lo que hubiera cambiado.
      if (asIs || _selected != _current) await FluxerThemes.choose(fluxer);
    } else if (apply && saved != null && mounted) {
      await fluxerApplySavedTheme(context, saved);
    } else if (apply && _selected != _current && mounted) {
      await pickTheme(context, _selected);
    }
    if (!mounted) return;
    if (widget.onDone case final done?) {
      done(asIs);
      return;
    }
    if (customize && GetIt.instance.isRegistered<SetupWizardGate>()) {
      GetIt.instance<SetupWizardGate>().beginRerun();
      context.go(Destinations.setup);
      return;
    }
    context.go(Destinations.home);
  }

  String _nameOf(AppLocalizations l10n, _Choice c) =>
      c.name ?? (c.saved != null ? '${c.saved!['name']}' : fluxerThemeName(l10n, c.spec));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = FluxerStrings.of(context);
    final fluxer = _fluxer(s);
    final others = _others;
    final choices = [...fluxer, ...others];
    _Choice? byKey(String? key) => choices.where((c) => c.key == key).firstOrNull;
    if (widget.propose && !_picked && _selected == _current && !_current.startsWith('fluxer:') && fluxer.isNotEmpty) {
      final proposed = fluxer.first;
      _selected = proposed.key;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _peek == null) _show(proposed);
      });
    }
    final selected = byKey(_selected) ?? byKey(_current) ?? choices.first;
    final shown = byKey(_peek) ?? selected;
    final groups = [
      (s.fluxerThemes, fluxer),
      (s.savedThemesShort, others.where((c) => c.saved != null).toList()),
      (s.otherThemes, others.where((c) => c.saved == null).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();

    // En el asistente en el móvil: vista previa, desplegable y botón para usarlo.
    if (_phone && widget.onDone != null) {
      final chosen = byKey(_selected) ?? selected;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: FluxerSetupPhoneStep(
          timeline: widget.timeline!,
          title: s.pickThemeTitle,
          preview: _preview(chosen),
          name: _nameOf(l10n, chosen),
          description: _description(l10n, s, chosen),
          picker: FluxerSetupDropdown<String>(
            label: s.pickThemeTitle,
            value: chosen.key,
            items: [
              for (final (title, list) in groups) ...[
                (null, title),
                for (final c in list) (c.key, _nameOf(l10n, c)),
              ],
            ],
            onChanged: (key) {
              final c = byKey(key);
              if (c == null) return;
              _picked = true;
              _show(c);
              setState(() => _selected = key);
            },
          ),
          useLabel: s.useTheme(_nameOf(l10n, chosen)),
          onUse: _busy ? null : () => unawaited(_finish(apply: true)),
          onSkip: _busy ? null : () => unawaited(_finish(apply: false)),
          onBack: _busy ? null : _back,
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: FluxerSetupBrandPage(
        timeline: widget.timeline ?? const SizedBox(),
        builder: (context, scale, pad) {
          final side = _phone ? pad : pad * 0.85;
          final list = _list(groups, l10n, s, scale);
          final detail = FluxerSetupDetail(
            name: _nameOf(l10n, shown),
            description: _description(l10n, s, shown),
            note: _brings(s, shown),
            preview: _preview(shown),
          );
          return FocusScope(
            autofocus: true,
            child: Column(
              children: [
                SizedBox(height: (_phone ? 12 : 14) * scale),
                Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: FluxerSetupTitle(s.pickThemeTitle, pick: widget.onDone != null)),
                SizedBox(height: 12 * scale),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    child: _phone
                        ? Column(
                            children: [
                              SizedBox(height: (MediaQuery.sizeOf(context).height * 0.27).clamp(150.0, 260.0), child: detail),
                              const SizedBox(height: 12),
                              Expanded(child: list),
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 24 * scale,
                            children: [Expanded(flex: 43, child: list), Expanded(flex: 57, child: detail)],
                          ),
                  ),
                ),
                _buttons(s, l10n, selected),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buttons(FluxerStrings s, AppLocalizations l10n, _Choice selected) {
    final wizard = widget.onDone != null;
    final buttons = [
      if (widget.onBack != null) FluxerSetupTextButton(label: s.back, onPressed: _busy ? null : _back),
      FluxerSetupTextButton(label: wizard ? s.skipKeepDefault : s.notNow, onPressed: _busy ? null : () => unawaited(_finish(apply: false))),
      if (!wizard) ...[
        FluxerSetupTextButton(
          label: s.customizeMore,
          onPressed: _busy ? null : () => unawaited(_finish(apply: true, customize: true)),
        ),
        FluxerSetupTextButton(
          label: s.useTheme(_nameOf(l10n, selected)),
          filled: true,
          focusNode: _useFocus,
          onPressed: _busy ? null : () => unawaited(_finish(apply: true)),
        ),
      ],
    ];
    return FluxerSetupFooter(buttons: buttons);
  }

  /// Todas las tarjetas a la vez, son pocas: así el foco encuentra la puesta.
  Widget _list(List<(String, List<_Choice>)> groups, AppLocalizations l10n, FluxerStrings s, double scale) {
    final columns = _phone ? 2 : 3;
    final gap = (_phone ? 12 : 14) * scale;
    return FluxerSetupPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (title, list) in groups) ...[
            Padding(
              padding: EdgeInsets.only(top: list == groups.first.$2 ? 0 : 18 * scale, bottom: 10 * scale),
              child: Text(
                title,
                style: TextStyle(fontFamily: fluxerSetupFont, color: Colors.white, fontSize: (_phone ? 17 : 20) * scale, fontWeight: FontWeight.w800),
              ),
            ),
            for (var i = 0; i < list.length; i += columns)
              Padding(
                padding: EdgeInsets.only(bottom: i + columns < list.length ? gap : 0),
                child: Row(
                  spacing: gap,
                  children: [
                    for (var k = i; k < i + columns; k++)
                      Expanded(
                        child: k >= list.length
                            ? const SizedBox()
                            : _ThemeCard(
                                key: ValueKey(list[k].key),
                                spec: list[k].spec,
                                name: _nameOf(l10n, list[k]),
                                rows: _settingsOf(list[k]).containsKey(UserPreferences.homeRowsStyle) ? s.themeWithRows : null,
                                selected: list[k].key == _selected,
                                autofocus: list[k].key == (widget.onDone != null ? _selected : _current),
                                scale: scale,
                                onFocus: () => _focus(list[k]),
                                onTap: () => unawaited(_tap(list[k])),
                              ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _description(AppLocalizations l10n, FluxerStrings s, _Choice c) {
    if (c.fluxer == FluxerThemes.dynamicId) return s.dynamicThemeHint(FluxerThemes.today?.name);
    if (c.fluxer case final id?) return FluxerThemes.byChoice(id)?.description ?? '';
    if (c.saved != null) return s.savedThemeHint(fluxerThemeName(l10n, c.spec));
    return s.themeDescription(c.spec.id) ?? c.spec.description ?? '';
  }

  /// Qué más cambia, en una línea.
  String _brings(FluxerStrings s, _Choice c) {
    final keys = _settingsOf(c).keys.toSet();
    final parts = [
      if (keys.intersection({UserPreferences.navbarPosition, UserPreferences.sidebarStyle, UserPreferences.topNavbarStyle, UserPreferences.bottomNavbarStyle}).isNotEmpty)
        s.partMenu,
      if (keys.contains(UserPreferences.mediaBarMode)) s.partHighlights,
      if (keys.contains(UserPreferences.homeRowsStyle)) s.partRows,
      if (keys.contains(UserPreferences.detailScreenStyle) || c.spec.screens != null) s.partDetails,
      if (keys.contains(UserPreferences.libraryStyle)) s.partLibraries,
      if (keys.contains(UserPreferences.seasonalSurprise)) s.partEffect,
    ];
    return parts.isEmpty ? s.themeOnlyColors : '${s.themeBrings}: ${parts.join(', ')}';
  }

  /// El inicio con los títulos del usuario, como queda con ese tema.
  Widget _preview(_Choice choice) {
    final size = setupPreviewSize();
    final effect = _settingsOf(choice)[UserPreferences.seasonalSurprise];
    final prefs = GetIt.instance<UserPreferences>();
    final border = choice.spec.borders.focusBorder.color;
    return ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: AspectRatio(
            aspectRatio: size.aspectRatio,
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border, width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SettingsPreviewScope(
                  controller: _values,
                  child: Stack(
                    key: ValueKey((choice.key, choice.spec.id)),
                    fit: StackFit.expand,
                    children: [
                      SetupPreview(child: settingsHomePreview(focusCard: true)),
                      if (effect is String && effect != UserPreferences.seasonalNone)
                        ClipRect(
                          child: FittedBox(
                            fit: BoxFit.fill,
                            child: SizedBox.fromSize(
                              size: size,
                              child: SeasonalEffectsHost(
                                effect: effect,
                                density: prefs.get(UserPreferences.seasonalDensity),
                                reducedFrameRate: prefs.resolveDevicePerformanceTier() == DevicePerformanceTier.reduced,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeCard extends StatefulWidget {
  const _ThemeCard({
    super.key,
    required this.spec,
    required this.name,
    required this.rows,
    required this.selected,
    required this.autofocus,
    required this.scale,
    required this.onFocus,
    required this.onTap,
  });

  final ThemeSpec spec;
  final String name;

  /// Trae su estilo de filas: lleva una marca, con este texto.
  final String? rows;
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
                      if (widget.rows != null)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(color: const Color(0xCC00020F), borderRadius: BorderRadius.circular(5)),
                            child: Icon(Icons.view_agenda_outlined, size: 14 * scale, color: FluxerSetupBrand.accent, semanticLabel: widget.rows),
                          ),
                        ),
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
