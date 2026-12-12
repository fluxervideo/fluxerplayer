// FluxerPlayer: Ajustes → Logros.

import 'package:flutter/material.dart';

import '../../ui/widgets/settings/preference_tiles.dart';
import '../../ui/screens/settings/settings_app_bar.dart';
import '../../ui/widgets/adaptive/adaptive_list_section.dart';
import '../fluxer_strings.dart';
import 'fluxer_achievements.dart';

class FluxerAchievementsSettingsScreen extends StatelessWidget {
  const FluxerAchievementsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Scaffold(
      appBar: buildSettingsAppBar(context, Text(s.achievements)),
      body: ListView(
        children: [
          adaptiveListSection(
            children: [
              SwitchPreferenceTile(
                preference: FluxerAchievements.enabledPreference,
                title: s.achievementsEnable,
                subtitle: s.achievementsEnableHint,
                icon: Icons.emoji_events_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
