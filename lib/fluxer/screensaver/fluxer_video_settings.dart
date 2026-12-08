// FluxerPlayer: en Ajustes › Salvapantallas, la categoría y el vídeo.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../preference/user_preferences.dart';
import '../../ui/widgets/adaptive/adaptive_list_section.dart';
import '../../ui/widgets/settings/preference_tiles.dart';
import '../../ui/widgets/settings/settings_preview_scope.dart';
import '../../ui/widgets/settings/settings_section_header.dart';
import '../fluxer_strings.dart';
import 'fluxer_screensaver_videos.dart';

class FluxerVideoSettings extends StatefulWidget {
  const FluxerVideoSettings({super.key});

  @override
  State<FluxerVideoSettings> createState() => _FluxerVideoSettingsState();
}

class _FluxerVideoSettingsState extends State<FluxerVideoSettings> {
  final _prefs = GetIt.instance<UserPreferences>();

  @override
  void initState() {
    super.initState();
    _prefs.addListener(_changed);
    // Al abrirlo, lo último del Hub.
    unawaited(FluxerScreensaverVideos.refresh().catchError((_) {}));
  }

  @override
  void dispose() {
    _prefs.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final videos = FluxerScreensaverVideos.videoPreference;
    final category = FluxerScreensaverVideos.category(_prefs.get(FluxerScreensaverVideos.categoryPreference));
    if (category == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeader(s.screensaverVideos),
        adaptiveListSection(
          children: [
            _tile(
              title: s.screensaverCategory,
              icon: Icons.category,
              preference: FluxerScreensaverVideos.categoryPreference,
              current: category.id,
              options: {for (final c in FluxerScreensaverVideos.categories) c.id: c.name},
            ),
            _tile(
              title: s.screensaverVideo,
              icon: Icons.ondemand_video,
              preference: videos,
              current: FluxerScreensaverVideos.video(category.id, _prefs.get(videos))!.youtubeId,
              options: {for (final v in category.videos) v.youtubeId: v.name},
            ),
          ],
        ),
      ],
    );
  }

  Widget _tile({
    required String title,
    required IconData icon,
    required Preference<String> preference,
    required String current,
    required Map<String, String> options,
  }) {
    final keys = options.keys.toList();
    return SettingsPreviewReporter(
      describe: () => SettingsPreviewEntry(
        prefKey: preference.key,
        title: title,
        options: options.values.toList(),
        currentIndex: () => keys.indexOf(current),
      ),
      child: TvFocusHighlight(
        builder: (context, focused) => ListTile(
          leading: buildSettingsLeadingIconShell(
            context,
            icon: Icon(icon),
            focused: focused,
            iconColor: focused && settingsTileInvertsOnFocus
                ? AppColors.black.withValues(alpha: 0.54)
                : AppColorScheme.onSurface.withValues(alpha: 0.78),
          ),
          title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          trailing: buildSettingsSelectionBubble(context, options[current]!, focused),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          onTap: () => _pick(context, title, preference, current, options),
        ),
      ),
    );
  }

  Future<void> _pick(
    BuildContext context,
    String title,
    Preference<String> preference,
    String current,
    Map<String, String> options,
  ) async {
    final preview = SettingsPreviewScope.maybeOf(context);
    final picked = await showSettingsPicker<String>(
      context,
      title: title,
      values: options.keys.toList(),
      current: current,
      labelOf: (key) => options[key]!,
      onTry: preview == null ? null : (value, index) => preview.tryValue(preference.key, value, index: index),
    );
    preview?.clearTry(preference.key);
    if (picked != null && picked != current) await _prefs.set(preference, picked);
  }
}
