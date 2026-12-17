// FluxerPlayer: elegir tema, desde Ajustes o como un paso del asistente del
// principio. Cada tema se ve en su tarjeta y, al marcarlo, en toda la
// pantalla. Salir sin elegir no cambia nada.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/setup/setup_wizard_gate.dart';
import '../../ui/screens/settings/theme_pick.dart';
import '../../ui/theme/app_theme_controller.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../fluxer_sync.dart';
import '../hub/fluxer_hub_client.dart';
import '../widgets/fluxer_wizard_button.dart';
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
  const FluxerThemePickerScreen({super.key, this.timeline, this.onDone, this.onBack});

  /// Los pasos del asistente, arriba.
  final Widget? timeline;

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
}

class _FluxerThemePickerScreenState extends State<FluxerThemePickerScreen> {
  final _useFocus = FocusNode(debugLabel: 'fluxer_theme_use');
  late final String _current;
  late String _selected;
  late final List<ThemeSpec> _themes;
  List<_Choice> _saved = const [];
  AppThemeController? _controller;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _themes = ThemeRegistry.availableThemes.values.toList()
      ..sort((a, b) => _rank(a.id).compareTo(_rank(b.id)));
    if (fluxerAppearanceOnlySync) unawaited(_loadSaved());
    unawaited(FluxerThemes.refresh().then((_) {
      if (mounted) setState(() {});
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
    _controller?.endPreview();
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

  void _select(_Choice choice) {
    final spec = choice.spec;
    if (_selected == choice.key) return;
    setState(() => _selected = choice.key);
    if (choice.key == _current) {
      _controller?.endPreview();
    } else {
      _controller?.preview(spec);
    }
  }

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

  Widget _footer(FluxerStrings s, Widget buttons) => widget.timeline == null || PlatformDetection.useMobileUi
      ? buttons
      : Row(children: [_footerText(s), Expanded(child: buttons)]);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = FluxerStrings.of(context);
    final fluxer = _fluxer(s);
    final others = _others;
    final choices = [...fluxer, ...others];
    final selected = choices.firstWhere((c) => c.key == _selected, orElse: () => choices.firstWhere((c) => c.key == _current, orElse: () => choices.first));
    String nameOf(_Choice c) => c.name ?? (c.saved != null ? '${c.saved!['name']}' : fluxerThemeName(l10n, c.spec));
    final notNow = FluxerWizardButton(
      label: widget.onDone == null ? s.notNow : s.skip,
      onPressed: _busy ? null : () => unawaited(_finish(apply: false)),
    );
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final pad = PlatformDetection.isTV ? 48.0 : 20.0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: SafeArea(
          child: Padding(
            padding: widget.timeline != null ? EdgeInsets.fromLTRB(pad, PlatformDetection.isTV ? 24 : 18, pad, pad * 0.5) : EdgeInsets.fromLTRB(pad, pad * 0.8, pad, pad * 0.6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.timeline case final timeline?) ...[timeline, const SizedBox(height: 10)],
                Text(
                  s.pickThemeTitle,
                  style: TextStyle(color: AppColorScheme.onBackground, fontSize: !wide ? 24 : widget.timeline != null ? 26 : 30, fontWeight: FontWeight.w800),
                ),
                if (widget.timeline == null) ...[
                  const SizedBox(height: 6),
                  Text(
                    s.pickThemeSubtitle,
                    style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 14),
                  ),
                ],
                SizedBox(height: widget.timeline == null ? 20 : 12),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      for (final (title, list) in [
                        if (fluxer.isNotEmpty) (s.fluxerThemes, fluxer),
                        (fluxer.isEmpty ? null : s.otherThemes, others),
                      ]) ...[
                        if (title != null)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.only(top: list == others ? 20 : 0, bottom: 10),
                              child: Text(title, style: TextStyle(color: AppColorScheme.onBackground, fontSize: 17, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: wide ? 300 : 220,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: widget.timeline != null && wide ? 1.2 : 0.92,
                    ),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final choice = list[i];
                      return _ThemeCard(
                        key: ValueKey(choice.key),
                        spec: choice.spec,
                        name: nameOf(choice),
                        // En dos columnas no cabe: ya sale marcado.
                        badge: !wide && widget.timeline != null
                            ? null
                            : choice.key == _current
                            ? s.currentTheme
                            : choice.saved != null
                                ? s.savedThemeBadge
                                : null,
                        selected: choice.key == _selected,
                        autofocus: choice.key == _current,
                        onFocus: () => _select(choice),
                        onTap: () {
                          // En el asistente, elegirlo ya es aceptarlo.
                          if (widget.onDone != null) {
                            if (_busy) return;
                            _selected = choice.key;
                            unawaited(_finish(apply: true));
                            return;
                          }
                          _select(choice);
                          _useFocus.requestFocus();
                        },
                      );
                    },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _footer(s, fluxerWizardButtonRow(
                  secondary: [
                    if (widget.onBack != null) FluxerWizardButton(label: s.back, onPressed: _busy ? null : _back),
                    if (widget.onDone == null) ...[
                      notNow,
                      FluxerWizardButton(
                        label: s.customizeMore,
                        onPressed: _busy ? null : () => unawaited(_finish(apply: true, customize: true)),
                      ),
                    ],
                  ],
                  primary: widget.onDone != null
                      ? notNow
                      : FluxerWizardButton(
                          label: s.useTheme(nameOf(selected)),
                          filled: true,
                          focusNode: _useFocus,
                          onPressed: _busy ? null : () => unawaited(_finish(apply: true)),
                        ),
                )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _footerText(FluxerStrings s) => Text(
      s.setupLater,
      style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 13),
    );

class _ThemeCard extends StatefulWidget {
  const _ThemeCard({
    super.key,
    required this.spec,
    required this.name,
    required this.badge,
    required this.selected,
    required this.autofocus,
    required this.onFocus,
    required this.onTap,
  });

  final ThemeSpec spec;
  final String name;
  final String? badge;
  final bool selected;
  final bool autofocus;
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
    final ring = _focused || widget.selected;
    return InkWell(
      autofocus: widget.autofocus,
      borderRadius: BorderRadius.circular(16),
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f && PlatformDetection.isTV) widget.onFocus();
      },
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: ring ? AppColorScheme.accent : AppColorScheme.onSurface.withValues(alpha: 0.12),
            width: ring ? (_focused ? 3 : 2) : 1,
          ),
          boxShadow: _focused ? [BoxShadow(color: AppColorScheme.accent.withValues(alpha: 0.35), blurRadius: 14)] : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _MiniPreview(c, widget.spec.borders)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColorScheme.onSurface, fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                if (widget.badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColorScheme.accent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(widget.badge!, style: TextStyle(color: AppColorScheme.onSurface, fontSize: 11)),
                  ),
                if (widget.selected) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.check_circle, color: AppColorScheme.accent, size: 20),
                ],
              ],
            ),
          ],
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
