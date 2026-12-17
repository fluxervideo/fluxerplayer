// FluxerPlayer: los temas Fluxer en Ajustes › Tema de la aplicación, encima de
// los demás, y la pregunta del asistente al elegir uno.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../fluxer_strings.dart';
import '../widgets/fluxer_tile.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_themes.dart';

/// Se redibuja con los ajustes: quien la pone escucha las preferencias.
class FluxerThemesSection extends StatefulWidget {
  const FluxerThemesSection({super.key});

  @override
  State<FluxerThemesSection> createState() => _FluxerThemesSectionState();
}

class _FluxerThemesSectionState extends State<FluxerThemesSection> {
  @override
  void initState() {
    super.initState();
    unawaited(FluxerThemes.refresh());
  }

  Widget _tile({required String id, required String name, required String text, required ThemeSpec spec, required bool selected}) => FluxerTile(
        key: ValueKey('fluxer_theme_$id'),
        leading: _Swatch(spec),
        title: Text(name),
        subtitle: text.isEmpty ? null : Text(text),
        trailing: selected ? Icon(Icons.check_circle, color: AppColorScheme.accent) : null,
        onTap: () => unawaited(FluxerThemes.choose(id)),
      );

  @override
  Widget build(BuildContext context) {
    final themes = FluxerThemes.selectable;
    final today = FluxerThemes.today;
    if (themes.isEmpty && today == null) return const SizedBox.shrink();
    final s = FluxerStrings.of(context);
    final text = Theme.of(context).textTheme;
    final active = FluxerThemes.active;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.fluxerThemes, style: text.titleMedium),
        const SizedBox(height: 4),
        Text(s.fluxerThemesHint, style: text.bodySmall),
        const SizedBox(height: 8),
        if (today != null)
          _tile(
            id: FluxerThemes.dynamicId,
            name: s.dynamicTheme,
            text: s.dynamicThemeHint(today.name),
            spec: today.spec,
            selected: active != null && FluxerThemes.isDynamic,
          ),
        for (final theme in themes)
          _tile(
            id: theme.id,
            name: theme.name,
            text: theme.description,
            spec: theme.spec,
            selected: active?.id == theme.id && !FluxerThemes.isDynamic,
          ),
        if (active != null)
          FluxerTile(
            leading: const Icon(Icons.restore),
            title: Text(s.removeFluxerTheme),
            subtitle: Text(s.removeFluxerThemeHint),
            onTap: () => unawaited(FluxerThemes.choose('')),
          ),
        const SizedBox(height: 20),
        Text(s.otherThemes, style: text.titleMedium),
        const SizedBox(height: 8),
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
                FluxerWizardButton(label: s.themeAsIs, filled: true, autofocus: true, expand: true, onPressed: () => Navigator.pop(context, false)),
                const SizedBox(height: 10),
                FluxerWizardButton(label: s.themeCustomize, expand: true, onPressed: () => Navigator.pop(context, true)),
              ],
            ),
          ),
        );
      },
    );
