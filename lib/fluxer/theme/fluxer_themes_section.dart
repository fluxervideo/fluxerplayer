// FluxerPlayer: Ajustes › Tema, el único sitio donde se cambia el aspecto:
// elegir el tema, personalizarlo y ver lo que se tiene bloqueado.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/screens/settings/screensaver_settings_screen.dart';
import '../../ui/screens/settings/settings_app_bar.dart';
import '../../ui/screens/settings/theme_store_screen.dart';
import '../../ui/screensaver/screensaver_controller.dart';
import '../../ui/widgets/settings/settings_panel.dart';
import '../../ui/widgets/settings/settings_preview_scope.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_hover_focus.dart';
import '../widgets/fluxer_tile.dart';
import 'fluxer_date_tiles.dart';
import 'fluxer_theme_customize.dart';
import 'fluxer_themes.dart';

EdgeInsets _padding(BuildContext context) => EdgeInsets.fromLTRB(8, 12, 8, (PlatformDetection.isTV ? 96 : 24) + MediaQuery.paddingOf(context).bottom);

class FluxerThemeSettingsScreen extends StatefulWidget {
  const FluxerThemeSettingsScreen({super.key});

  @override
  State<FluxerThemeSettingsScreen> createState() => _FluxerThemeSettingsScreenState();
}

class _FluxerThemeSettingsScreenState extends State<FluxerThemeSettingsScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(FluxerThemes.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Scaffold(
      appBar: buildSettingsAppBar(context, Text(s.themeTitle)),
      body: ListenableBuilder(
        listenable: GetIt.instance<UserPreferences>(),
        builder: (context, _) => ListView(
          padding: _padding(context),
          children: [
            FluxerTile(
              autofocus: true,
              leading: const Icon(Icons.style_outlined),
              title: Text(s.yourTheme),
              subtitle: Text(FluxerThemesScreen.current(s)),
              onTap: () => context.pushSettingsScreen(const FluxerThemesScreen()),
            ),
            FluxerTile(
              leading: const Icon(Icons.tune_rounded),
              title: Text(s.themeCustomize),
              subtitle: Text(s.themeCustomizeHint),
              onTap: () => context.pushSettingsScreen(const FluxerThemeCustomizeScreen(), autofocus: false),
            ),
            FluxerTile(
              leading: const Icon(Icons.lock_outline_rounded),
              title: Text(s.themeLocked),
              subtitle: Text(FluxerThemes.locks.isEmpty ? s.themeNoneLocked : s.themeLocksHint),
              onTap: () => context.pushSettingsScreen(const FluxerThemeCustomizeScreen(locks: true), autofocus: false),
            ),
            if (ScreensaverController.supported)
              FluxerTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text(s.screensaverWhen),
                subtitle: Text(s.screensaverWhenHint),
                onTap: () => context.pushSettingsScreen(const ScreensaverSettingsScreen()),
              ),
            const FluxerDateTiles(),
            FluxerTile(
              leading: const Icon(Icons.storefront_outlined),
              title: Text(s.themeMoreColors),
              subtitle: Text(AppLocalizations.of(context).themeStoreSubtitle),
              onTap: () => context.pushSettingsScreen(const ThemeStoreScreen()),
            ),
          ],
        ),
      ),
    );
  }
}

/// La lista de temas. Pasar por uno lo enseña; elegirlo lo pone.
class FluxerThemesScreen extends StatefulWidget {
  const FluxerThemesScreen({super.key});

  /// El puesto, para la opción de Ajustes.
  static String current(FluxerStrings s) => switch (FluxerThemes.active) {
        null => '',
        final theme when FluxerThemes.isDynamic => '${s.dynamicTheme} · ${theme.name}',
        final theme => theme.name,
      };

  @override
  State<FluxerThemesScreen> createState() => _FluxerThemesScreenState();
}

class _FluxerThemesScreenState extends State<FluxerThemesScreen> {
  bool _loading = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(FluxerThemes.refresh().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    }));
  }

  @override
  void dispose() {
    _timer?.cancel();
    scheduleMicrotask(FluxerThemes.endTry);
    super.dispose();
  }

  void _peek(String id, String name, String text) {
    SettingsPreviewScope.maybeOf(context)?.focus(SettingsPreviewEntry(title: name, prefKey: UserPreferences.focusColor.key, description: text));
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 220), () {
      if (mounted) id == FluxerThemes.choice ? FluxerThemes.endTry() : FluxerThemes.tryOut(choice: id);
    });
  }

  Future<void> _choose(String id) async {
    _timer?.cancel();
    if (id != FluxerThemes.choice) await FluxerThemes.choose(id);
    FluxerThemes.endTry();
  }

  Widget _tile({required String id, required String name, required String text, required ThemeSpec spec}) {
    final selected = id == FluxerThemes.choice;
    return FluxerHoverFocus(
      key: ValueKey('fluxer_theme_$id'),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (focused && !PlatformDetection.useMobileUi) _peek(id, name, text);
        },
        child: FluxerTile(
          autofocus: selected,
          leading: _Swatch(spec),
          title: Text(name),
          subtitle: text.isEmpty ? null : Text(text),
          trailing: selected ? Icon(Icons.check_circle, color: AppColorScheme.accent) : const SizedBox.shrink(),
          onTap: () => unawaited(_choose(id)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: buildSettingsAppBar(context, Text(FluxerStrings.of(context).yourTheme)),
        body: ListenableBuilder(listenable: GetIt.instance<UserPreferences>(), builder: (context, _) => _list(context)),
      );

  Widget _list(BuildContext context) {
    final themes = FluxerThemes.selectable;
    final today = FluxerThemes.today;
    final s = FluxerStrings.of(context);
    return ListView(
      padding: _padding(context),
      children: [
        if (themes.isEmpty && today == null)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: _loading ? const CircularProgressIndicator() : Text(s.hubUnavailable)),
          ),
        if (today != null) _tile(id: FluxerThemes.dynamicId, name: s.dynamicTheme, text: s.dynamicThemeHint(today.name), spec: today.spec),
        for (final theme in themes) _tile(id: theme.id, name: theme.name, text: theme.description, spec: theme.spec),
      ],
    );
  }
}

/// Personalizar el tema puesto, con la vista previa de Ajustes al lado.
class FluxerThemeCustomizeScreen extends StatefulWidget {
  const FluxerThemeCustomizeScreen({super.key, this.locks = false});

  final bool locks;

  @override
  State<FluxerThemeCustomizeScreen> createState() => _FluxerThemeCustomizeScreenState();
}

class _FluxerThemeCustomizeScreenState extends State<FluxerThemeCustomizeScreen> {
  final _list = GlobalKey<FluxerThemeCustomizeState>();
  String? _title;

  @override
  void initState() {
    super.initState();
    SettingsPanel.backHandlers.add(_back);
  }

  @override
  void dispose() {
    SettingsPanel.backHandlers.remove(_back);
    super.dispose();
  }

  /// Atrás, primero dentro de la lista.
  bool _back() => (ModalRoute.of(context)?.isCurrent ?? false) && (_list.currentState?.back() ?? false);

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Scaffold(
      appBar: buildSettingsAppBar(
        context,
        Text(_title ?? (widget.locks ? s.themeLocked : s.themeCustomize)),
        leading: BackButton(onPressed: () => _back() ? null : Navigator.of(context).pop()),
      ),
      body: FluxerThemeCustomize(key: _list, locks: widget.locks, onTitle: (title) => setState(() => _title = title)),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.spec);

  final ThemeSpec spec;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final color in [spec.colors.background, spec.colors.surface, spec.colors.accent, spec.borders.focusBorder.color])
                Expanded(child: ColoredBox(color: color)),
            ],
          ),
        ),
      );
}
