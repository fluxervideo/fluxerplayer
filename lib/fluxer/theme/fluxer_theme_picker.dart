// FluxerPlayer: elegir tema, una vez, al llegar al inicio (también a quien ya
// usaba la app). Cada tema se ve en su tarjeta y, al marcarlo, en toda la
// pantalla. Salir sin elegir no cambia nada.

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

const String fluxerThemePickerPath = '/fluxer-theme';

/// Versión de la pantalla: al añadirle algo se sube y vuelve a salir a todos,
/// una vez. 1: temas. 2: «Personalizar más» (preguntas del asistente).
const _pickerVersion = 2;
final _shownPref = Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0);

final GoRoute fluxerThemePickerRoute = GoRoute(
  path: fluxerThemePickerPath,
  builder: (context, state) => const FluxerThemePickerScreen(),
);

/// Al ir al inicio por primera vez, la pantalla de elegir tema.
String? fluxerThemePickerRedirect(String path) {
  if (path != Destinations.home || PreviewMode.active) return null;
  try {
    if (GetIt.instance<UserPreferences>().get(_shownPref) >= _pickerVersion) return null;
  } catch (_) {
    return null;
  }
  return fluxerThemePickerPath;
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
  const FluxerThemePickerScreen({super.key});

  @override
  State<FluxerThemePickerScreen> createState() => _FluxerThemePickerScreenState();
}

class _FluxerThemePickerScreenState extends State<FluxerThemePickerScreen> {
  final _useFocus = FocusNode(debugLabel: 'fluxer_theme_use');
  late final String _current;
  late String _selected;
  late final List<ThemeSpec> _themes;
  AppThemeController? _controller;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _themes = ThemeRegistry.availableThemes.values.toList()
      ..sort((a, b) => _rank(a.id).compareTo(_rank(b.id)));
  }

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

  void _select(ThemeSpec spec) {
    if (_selected == spec.id) return;
    setState(() => _selected = spec.id);
    if (spec.id == _current) {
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
    if (apply && _selected != _current && mounted) await pickTheme(context, _selected);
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
    final selectedSpec = _themes.firstWhere((t) => t.id == _selected, orElse: () => _themes.first);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final pad = PlatformDetection.isTV ? 48.0 : 20.0;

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
                    itemCount: _themes.length,
                    itemBuilder: (context, i) {
                      final spec = _themes[i];
                      return _ThemeCard(
                        spec: spec,
                        name: fluxerThemeName(l10n, spec),
                        badge: spec.id == _current ? s.currentTheme : null,
                        selected: spec.id == _selected,
                        autofocus: spec.id == _current,
                        onFocus: () => _select(spec),
                        onTap: () {
                          _select(spec);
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
                      child: Text(s.useTheme(fluxerThemeName(l10n, selectedSpec))),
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
