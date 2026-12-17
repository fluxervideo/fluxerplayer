// FluxerPlayer: «Mi tema»: lo que el usuario tenía (tema, color de enfoque y
// disposición) antes de elegir otro tema, para poder volver a ello.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../data/services/plugin_sync_service.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/theme/app_theme_controller.dart';
import '../fluxer_strings.dart';
import 'fluxer_themes.dart';

final _pref = Preference<String>(key: 'fluxer_my_theme', defaultValue: '');

class FluxerMyTheme {
  const FluxerMyTheme(this.themeId, this.focus, this.layout);

  final String themeId;
  final AppTheme? focus;
  final Map<String, dynamic> layout;

  static FluxerMyTheme? read() {
    final raw = GetIt.instance<UserPreferences>().get(_pref);
    if (raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final themeId = data['theme'];
      if (themeId is! String || themeId.isEmpty) return null;
      final focus = AppTheme.values.where((t) => t.name == data['focus']).firstOrNull;
      final layout = data['layout'];
      return FluxerMyTheme(themeId, focus, layout is Map ? Map<String, dynamic>.from(layout) : const {});
    } catch (_) {
      return null;
    }
  }

  /// Antes de cambiar a [newThemeId]. Se guarda si el usuario está en su tema
  /// (o aún no hay nada guardado), así recoge sus últimos cambios; si está
  /// probando otro tema, lo guardado no se toca.
  static Future<void> rememberBefore(BuildContext context, String newThemeId) async {
    if (FluxerThemes.active != null) return; // Lo suyo sigue guardado debajo.
    final current = AppThemeScope.of(context).pickedThemeId;
    if (current == newThemeId) return;
    final saved = read();
    if (saved != null && saved.themeId != current) return;
    final prefs = GetIt.instance<UserPreferences>();
    final sync = GetIt.instance<PluginSyncService>();
    final layout = sync.localSyncedValues(PluginSyncService.themeLayoutKeys)..removeWhere((_, v) => v == null);
    await prefs.set(
      _pref,
      jsonEncode({'theme': current, 'focus': prefs.get(UserPreferences.focusColor).name, 'layout': layout}),
    );
  }

  /// Vuelve al tema, el color de enfoque y la disposición guardados.
  Future<void> restore(BuildContext context) async {
    final prefs = GetIt.instance<UserPreferences>();
    await AppThemeScope.of(context).applyThemeById(prefs, themeId);
    if (focus != null) await prefs.set(UserPreferences.focusColor, focus!);
    if (layout.isNotEmpty) await GetIt.instance<PluginSyncService>().writeSyncedValues(layout);
  }
}

/// En Ajustes › Tema de la aplicación: volver a «Mi tema».
class FluxerMyThemeTile extends StatelessWidget {
  const FluxerMyThemeTile({super.key, required this.mine, required this.themeName});

  final FluxerMyTheme mine;
  final String themeName;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.restore),
        title: Text(s.myTheme),
        subtitle: Text(s.myThemeSubtitle(themeName)),
        onTap: () => mine.restore(context),
      ),
    );
  }
}
