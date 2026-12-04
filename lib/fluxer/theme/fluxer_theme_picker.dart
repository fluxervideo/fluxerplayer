// FluxerPlayer: elegir tema, una vez, al llegar al inicio (también a quien ya
// usaba la app). Primero una pregunta (elegir u omitir); luego cada tema se ve
// en su tarjeta y, al marcarlo, en toda la pantalla. Salir sin elegir no
// cambia nada.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../preview/preview_mode.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/setup/setup_wizard_gate.dart';
import '../../ui/screens/settings/theme_pick.dart';
import '../../ui/theme/app_theme_controller.dart';
import '../../ui/widgets/focus/focusable_button.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../fluxer_sync.dart';
import '../hub/fluxer_hub_client.dart';
import '../update/fluxer_auto_update.dart';
import 'fluxer_saved_themes.dart';

const String fluxerThemePickerPath = '/fluxer-theme';

/// Versión de la pantalla: al añadirle algo se sube y vuelve a salir a todos,
/// una vez. 1: temas. 2: «Personalizar más» (preguntas del asistente).
/// 3: pregunta al empezar y temas guardados.
const _pickerVersion = 3;
final _shownPref = Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0);

final GoRoute fluxerThemePickerRoute = GoRoute(
  path: fluxerThemePickerPath,
  builder: (context, state) => FluxerThemePickerScreen(intro: state.uri.queryParameters['intro'] == '1'),
);

/// Al ir al inicio por primera vez, la pantalla de elegir tema.
String? fluxerThemePickerRedirect(String path) {
  if (path != Destinations.home || PreviewMode.active) return null;
  try {
    if (GetIt.instance<UserPreferences>().get(_shownPref) >= _pickerVersion) return null;
  } catch (_) {
    return null;
  }
  return '$fluxerThemePickerPath?intro=1';
}

/// El nombre de un tema como sale en Ajustes.
String fluxerThemeName(AppLocalizations l10n, ThemeSpec spec) => switch (spec.id) {
      ThemeRegistry.moonfinId => l10n.themeMoonfin,
      ThemeRegistry.neonPulseId => l10n.themeNeonPulse,
      ThemeRegistry.glassId => l10n.themeGlass,
      ThemeRegistry.eightbitHeroId => l10n.theme8BitHero,
      _ => spec.displayName,
    };

class FluxerThemePickerScreen extends StatefulWidget {
  const FluxerThemePickerScreen({super.key, this.intro = false});

  /// Abierta sola al llegar al inicio: antes, la pregunta.
  final bool intro;

  @override
  State<FluxerThemePickerScreen> createState() => _FluxerThemePickerScreenState();
}

/// Una tarjeta: un tema de la app o uno guardado por el usuario (con su nombre,
/// sobre un tema de la app).
class _Choice {
  const _Choice(this.key, this.spec, {this.saved});

  final String key;
  final ThemeSpec spec;
  final Map<String, dynamic>? saved;
}

class _FluxerThemePickerScreenState extends State<FluxerThemePickerScreen> {
  final _useFocus = FocusNode(debugLabel: 'fluxer_theme_use');
  late final String _current;
  late String _selected;
  late final List<ThemeSpec> _themes;
  List<_Choice> _saved = const [];
  AppThemeController? _controller;
  bool _busy = false;
  late bool _intro = widget.intro;

  /// En la pregunta: actualizar solo, marcado de entrada para todos.
  bool _autoUpdate = true;

  Future<void> _leaveIntro({required bool skip}) async {
    await FluxerAutoUpdate.setEnabled(_autoUpdate);
    if (!mounted) return;
    if (skip) {
      await _finish(apply: false);
    } else {
      setState(() => _intro = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _themes = ThemeRegistry.availableThemes.values.toList()
      ..sort((a, b) => _rank(a.id).compareTo(_rank(b.id)));
    if (fluxerAppearanceOnlySync) unawaited(_loadSaved());
  }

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

  List<_Choice> get _choices => [..._saved, for (final spec in _themes) _Choice(spec.id, spec)];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    _controller = AppThemeScope.of(context);
    _current = _controller!.pickedThemeId;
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

  /// Con [customize], después del tema van las preguntas del asistente de
  /// Moonfin (barra, filas, ficha), partiendo de lo que trae el tema.
  Future<void> _finish({required bool apply, bool customize = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    await GetIt.instance<UserPreferences>().set(_shownPref, _pickerVersion);
    _controller?.endPreview();
    final saved = _choices.where((c) => c.key == _selected).firstOrNull?.saved;
    if (apply && saved != null && mounted) {
      await fluxerApplySavedTheme(context, saved);
    } else if (apply && _selected != _current && mounted) {
      await pickTheme(context, _selected);
    }
    if (!mounted) return;
    if (customize && GetIt.instance.isRegistered<SetupWizardGate>()) {
      GetIt.instance<SetupWizardGate>().beginRerun();
      context.go(Destinations.setup);
      return;
    }
    context.go(Destinations.home);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = FluxerStrings.of(context);
    final choices = _choices;
    final selected = choices.firstWhere((c) => c.key == _selected, orElse: () => choices.firstWhere((c) => c.key == _current, orElse: () => choices.first));
    String nameOf(_Choice c) => c.saved != null ? '${c.saved!['name']}' : fluxerThemeName(l10n, c.spec);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final pad = PlatformDetection.isTV ? 48.0 : 20.0;

    if (_intro) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_finish(apply: false));
        },
        child: Scaffold(
          backgroundColor: AppColorScheme.background,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(pad),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.palette_outlined, size: 56, color: AppColorScheme.accent),
                      const SizedBox(height: 16),
                      Text(
                        s.themeIntroTitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColorScheme.onBackground, fontSize: wide ? 28 : 22, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        s.themeIntroSubtitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.75), fontSize: 15),
                      ),
                      const SizedBox(height: 24),
                      Material(
                        color: AppColorScheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        child: CheckboxListTile(
                          value: _autoUpdate,
                          onChanged: (v) => setState(() => _autoUpdate = v ?? true),
                          activeColor: AppColorScheme.accent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          secondary: Icon(Icons.system_update_alt_rounded, color: AppColorScheme.accent),
                          title: Text(
                            s.autoUpdate,
                            style: TextStyle(color: AppColorScheme.onSurface, fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            s.autoUpdateIntroSubtitle,
                            style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.7)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          FocusableButton(
                            onPressed: _busy ? null : () => unawaited(_leaveIntro(skip: true)),
                            child: Text(s.skip),
                          ),
                          FocusableButton(
                            autofocus: true,
                            onPressed: _busy ? null : () => unawaited(_leaveIntro(skip: false)),
                            child: Text(s.themeIntroStart),
                          ),
                        ],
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

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_finish(apply: false));
      },
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, pad * 0.8, pad, pad * 0.6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.pickThemeTitle,
                  style: TextStyle(color: AppColorScheme.onBackground, fontSize: wide ? 30 : 24, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  s.pickThemeSubtitle,
                  style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 14),
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: GridView.builder(
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: wide ? 300 : 220,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 0.92,
                    ),
                    itemCount: choices.length,
                    itemBuilder: (context, i) {
                      final choice = choices[i];
                      return _ThemeCard(
                        key: ValueKey(choice.key),
                        spec: choice.spec,
                        name: nameOf(choice),
                        badge: choice.key == _current
                            ? s.currentTheme
                            : choice.saved != null
                                ? s.savedThemeBadge
                                : null,
                        selected: choice.key == _selected,
                        autofocus: choice.key == _current,
                        onFocus: () => _select(choice),
                        onTap: () {
                          _select(choice);
                          _useFocus.requestFocus();
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FocusableButton(
                      onPressed: _busy ? null : () => unawaited(_finish(apply: false)),
                      child: Text(s.notNow),
                    ),
                    FocusableButton(
                      onPressed: _busy ? null : () => unawaited(_finish(apply: true, customize: true)),
                      child: Text(s.customizeMore),
                    ),
                    FocusableButton(
                      focusNode: _useFocus,
                      onPressed: _busy ? null : () => unawaited(_finish(apply: true)),
                      child: Text(s.useTheme(nameOf(selected))),
                    ),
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
