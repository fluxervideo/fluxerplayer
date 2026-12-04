// FluxerPlayer: hasta 5 temas guardados con nombre, en el Hub (cuenta de
// Fluxer). Cada uno lleva el tema, el color de enfoque y la disposición.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../../data/services/plugin_sync_service.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/theme/app_theme_controller.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_client.dart';
import 'fluxer_my_theme.dart';

/// Aplica un tema guardado: el tema, el color de enfoque y, si se guardó en
/// este tipo de aparato, la disposición. Antes recuerda «Mi tema».
Future<void> fluxerApplySavedTheme(BuildContext context, Map<String, dynamic> theme) async {
  final themeId = theme['theme_id'];
  if (themeId is! String) return;
  final prefs = GetIt.instance<UserPreferences>();
  final sync = GetIt.instance<PluginSyncService>();
  final controller = AppThemeScope.of(context);
  await FluxerMyTheme.rememberBefore(context, themeId);
  await controller.applyThemeById(prefs, themeId);
  final focus = AppTheme.values.where((t) => t.name == theme['focus']).firstOrNull;
  if (focus != null) await prefs.set(UserPreferences.focusColor, focus);
  final layout = theme['layout'];
  if (theme['device_profile'] == sync.currentDeviceProfile && layout is Map && layout.isNotEmpty) {
    await sync.writeSyncedValues(Map<String, dynamic>.from(layout));
  }
}

class FluxerSavedThemes extends StatefulWidget {
  const FluxerSavedThemes({super.key, required this.themeName});

  /// El nombre visible de un tema por su id.
  final String Function(String themeId) themeName;

  @override
  State<FluxerSavedThemes> createState() => _FluxerSavedThemesState();
}

class _FluxerSavedThemesState extends State<FluxerSavedThemes> {
  List<Map<String, dynamic>>? _themes;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final themes = await FluxerHubClient.instance.playerThemes();
    if (!mounted) return;
    setState(() {
      _themes = themes;
      _loading = false;
    });
  }

  void _show(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    final s = FluxerStrings.of(context);
    final name = await showDialog<String>(context: context, builder: (_) => const _NameDialog());
    if (name == null || name.trim().isEmpty || !mounted) return;
    final prefs = GetIt.instance<UserPreferences>();
    final sync = GetIt.instance<PluginSyncService>();
    final layout = sync.localSyncedValues(PluginSyncService.themeLayoutKeys)..removeWhere((_, v) => v == null);
    setState(() => _busy = true);
    try {
      final themes = await FluxerHubClient.instance.savePlayerTheme({
        'name': name.trim(),
        'theme_id': AppThemeScope.of(context).pickedThemeId,
        'focus': prefs.get(UserPreferences.focusColor).name,
        'device_profile': sync.currentDeviceProfile,
        'layout': layout,
      });
      if (!mounted) return;
      if (themes == null) {
        _show(s.hubUnavailable);
      } else {
        setState(() => _themes = themes);
      }
    } on FluxerHubMessage catch (e) {
      if (mounted) _show(e.message ?? s.hubUnavailable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply(Map<String, dynamic> theme) => fluxerApplySavedTheme(context, theme);

  Future<void> _delete(Map<String, dynamic> theme) async {
    final s = FluxerStrings.of(context);
    final id = theme['id'];
    if (id is! int) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deleteThemeQuestion('${theme['name']}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(s.delete)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final themes = await FluxerHubClient.instance.deletePlayerTheme(id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (themes != null) _themes = themes;
    });
    if (themes == null) _show(s.hubUnavailable);
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final theme = Theme.of(context);
    final profile = GetIt.instance<PluginSyncService>().currentDeviceProfile;
    final themes = _themes ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.savedThemes, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(s.savedThemesSubtitle, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (_loading)
          const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
        else if (_themes == null)
          Text(s.hubUnavailable, style: theme.textTheme.bodySmall)
        else ...[
          for (final t in themes)
            Card(
              child: ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: Text('${t['name']}'),
                subtitle: Text(
                  t['device_profile'] == profile
                      ? widget.themeName('${t['theme_id']}')
                      : '${widget.themeName('${t['theme_id']}')} · ${s.savedOtherDevice}',
                ),
                onTap: _busy ? null : () => _apply(t),
                trailing: IconButton(
                  tooltip: s.delete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy ? null : () => _delete(t),
                ),
              ),
            ),
          if (themes.length < 5)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(s.saveCurrentTheme),
              ),
            ),
        ],
      ],
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog();

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return AlertDialog(
      title: Text(s.saveCurrentTheme),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(labelText: s.themeNameLabel),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, _controller.text), child: Text(s.save)),
      ],
    );
  }
}
