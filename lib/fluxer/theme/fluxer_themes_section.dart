// FluxerPlayer: Ajustes › Apariencia › Temas Fluxer: elegir uno (o el dinámico)
// y quitarlo, con lo que hace cada cosa. Y la pregunta del asistente.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../preference/user_preferences.dart';
import '../../ui/screens/settings/settings_app_bar.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_tile.dart';
import '../widgets/fluxer_hover_focus.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_decoration.dart';
import 'fluxer_themes.dart';

class FluxerThemesScreen extends StatefulWidget {
  const FluxerThemesScreen({super.key});

  /// El puesto, para la opción de Ajustes.
  static String current(FluxerStrings s) => switch (FluxerThemes.active) {
        null => s.fluxerThemesNone,
        final theme when FluxerThemes.isDynamic => '${s.dynamicTheme} · ${theme.name}',
        final theme => theme.name,
      };

  @override
  State<FluxerThemesScreen> createState() => _FluxerThemesScreenState();
}

class _FluxerThemesScreenState extends State<FluxerThemesScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(FluxerThemes.refresh().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    }));
  }

  Widget _tile({required bool first, required String id, required String name, required String text, required ThemeSpec spec, required bool selected}) => FluxerTile(
        key: ValueKey('fluxer_theme_$id'),
        autofocus: first,
        leading: _Swatch(spec),
        title: Text(name),
        subtitle: text.isEmpty ? null : Text(text),
        trailing: selected ? Icon(Icons.check_circle, color: AppColorScheme.accent) : null,
        onTap: () => unawaited(FluxerThemes.choose(id)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: buildSettingsAppBar(context, Text(FluxerStrings.of(context).fluxerThemes)),
        body: ListenableBuilder(listenable: GetIt.instance<UserPreferences>(), builder: (context, _) => _list(context)),
      );

  Widget _list(BuildContext context) {
    final themes = FluxerThemes.selectable;
    final today = FluxerThemes.today;
    final s = FluxerStrings.of(context);
    final text = Theme.of(context).textTheme;
    final active = FluxerThemes.active;
    final shown = GetIt.instance<UserPreferences>().get(FluxerDecoration.enabledPreference);
    final empty = themes.isEmpty && today == null;
    return ListView(
      padding: EdgeInsets.fromLTRB(8, 12, 8, 20 + MediaQuery.paddingOf(context).bottom),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Text(s.fluxerThemesHint, style: text.bodyMedium),
        ),
        if (empty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: _loading ? const CircularProgressIndicator() : Text(s.hubUnavailable)),
          ),
        if (today != null)
          _tile(
            first: true,
            id: FluxerThemes.dynamicId,
            name: s.dynamicTheme,
            text: s.dynamicThemeHint(today.name),
            spec: today.spec,
            selected: active != null && FluxerThemes.isDynamic,
          ),
        for (final theme in themes)
          _tile(
            first: today == null && theme == themes.first,
            id: theme.id,
            name: theme.name,
            text: theme.description,
            spec: theme.spec,
            selected: active?.id == theme.id && !FluxerThemes.isDynamic,
          ),
        if (!empty)
          FluxerTile(
            key: const ValueKey('fluxer_theme_decoration'),
            leading: const Icon(Icons.auto_awesome_outlined),
            title: Text(s.themeDecoration),
            subtitle: Text(s.themeDecorationHint),
            trailing: ExcludeFocus(child: IgnorePointer(child: Switch(value: shown, onChanged: (_) {}))),
            onTap: () => unawaited(GetIt.instance<UserPreferences>().set(FluxerDecoration.enabledPreference, !shown)),
          ),
        if (active != null)
          FluxerTile(
            leading: const Icon(Icons.restore),
            title: Text(s.removeFluxerTheme),
            subtitle: Text(s.removeFluxerThemeHint),
            onTap: () => unawaited(FluxerThemes.choose('')),
          ),
      ],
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

/// «Dejar como viene» (false) o «Personalizar» (true). Null si se sale.
Future<bool?> fluxerAskCustomizeTheme(BuildContext context, String name) => showDialog<bool>(
      context: context,
      builder: (context) {
        final s = FluxerStrings.of(context);
        return AlertDialog(
          backgroundColor: AppColorScheme.surface,
          title: Text(s.themeAsIsTitle),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.themeAsIsText(name)),
                const SizedBox(height: 20),
                FluxerHoverFocus(child: FluxerWizardButton(label: s.themeAsIs, filled: true, autofocus: true, expand: true, onPressed: () => Navigator.pop(context, false))),
                const SizedBox(height: 10),
                FluxerHoverFocus(child: FluxerWizardButton(label: s.themeCustomize, expand: true, onPressed: () => Navigator.pop(context, true))),
              ],
            ),
          ),
        );
      },
    );
