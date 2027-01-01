// FluxerPlayer: Ajustes → FluxerPlayer. Lo que no tiene Moonfin, junto.

import 'package:flutter/material.dart';

import '../../preference/preference_constants.dart';
import '../../ui/navigation/home_refresh_bus.dart';
import '../../ui/screens/settings/settings_app_bar.dart';
import '../../ui/widgets/adaptive/adaptive_list_section.dart';
import '../../ui/widgets/settings/preference_tiles.dart';
import '../../ui/widgets/settings/settings_panel.dart';
import '../ads/fluxer_banners.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming.dart';
import '../home_new/fluxer_home_arrange.dart';
import '../home_new/fluxer_new_home.dart';
import '../home_new/fluxer_phone_menu.dart';
import '../intro/fluxer_intro.dart';
import '../motion/fluxer_motion.dart';
import '../performance/fluxer_performance.dart';
import '../performance/fluxer_performance_screen.dart';
import '../sound/fluxer_sounds.dart';
import '../theme/fluxer_date_tiles.dart';
import '../theme/fluxer_page_transition.dart';
import '../theme/fluxer_themes.dart';
import '../universes/fluxer_universe_music.dart';
import '../widgets/fluxer_tile.dart';
import 'fluxer_setup_screen.dart';

class FluxerOwnSettingsScreen extends StatelessWidget {
  const FluxerOwnSettingsScreen({super.key});

  static const title = 'FluxerPlayer';

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Scaffold(
      appBar: buildSettingsAppBar(context, const Text(title)),
      body: ListView(
        children: [
          adaptiveListSection(
            children: [
              if (FluxerNewHome.enabled && FluxerHomeArrange.available)
                FluxerTile(
                  leading: const Icon(Icons.swap_vert_rounded),
                  title: Text(s.arrangeHome),
                  subtitle: Text(s.arrangeHomeHint),
                  onTap: () => FluxerHomeArrange.openFrom(context),
                ),
              if (FluxerPhoneMenu.offered)
                EnumPreferenceTile<NavbarPosition>(
                  preference: FluxerPhoneMenu.preference,
                  title: s.phoneMenu,
                  icon: Icons.view_sidebar_outlined,
                  values: FluxerPhoneMenu.preference.values,
                  labelOf: (v) => v == NavbarPosition.left ? s.phoneMenuLeft : s.phoneMenuBottom,
                ),
              SwitchPreferenceTile(
                preference: FluxerIntro.preference,
                title: s.intro,
                subtitle: s.introHint,
                icon: Icons.movie_filter_outlined,
              ),
              if (FluxerGaming.enabled)
                SwitchPreferenceTile(
                  preference: FluxerGaming.quietInVideo,
                  title: s.rewardsQuiet,
                  subtitle: s.rewardsQuietHint,
                  icon: Icons.notifications_off_outlined,
                ),
              SwitchPreferenceTile(
                preference: FluxerBanners.preference,
                title: s.banners,
                subtitle: s.bannersHint,
                icon: Icons.campaign_outlined,
                onChanged: homeRefreshBus.requestNowOrAfterNavigation,
              ),
              SwitchPreferenceTile(
                preference: FluxerMotion.preference,
                title: s.motion,
                subtitle: s.motionHint,
                icon: Icons.auto_awesome_motion_outlined,
              ),
              EnumPreferenceTile<FluxerSoundMode>(
                preference: FluxerSounds.preference,
                title: s.sounds,
                description: s.soundsHint,
                icon: Icons.music_note_outlined,
                labelOf: (v) => v.label(s),
                onChanged: FluxerSounds.changed,
              ),
              SwitchPreferenceTile(
                preference: FluxerUniverseMusic.preference,
                title: s.universeMusic,
                subtitle: s.universeMusicHint,
                icon: Icons.library_music_outlined,
              ),
              SliderPreferenceTile(
                preference: FluxerUniverseMusic.volume,
                title: s.universeMusicVolume,
                icon: Icons.volume_up_outlined,
                min: 0,
                max: 100,
                divisions: 20,
                labelOf: (v) => '$v %',
              ),
              if (!FluxerThemes.inUse)
                EnumPreferenceTile<FluxerPageTransition>(
                preference: FluxerPageTransition.preference,
                title: s.pageTransition,
                icon: Icons.animation,
                labelOf: (v) => v.label(s),
              ),
              if (!FluxerThemes.inUse) const FluxerDateTiles(),
              if (FluxerPerformance.offered)
                FluxerTile(
                  leading: const Icon(Icons.bolt_rounded),
                  title: Text(s.performanceTest),
                  subtitle: Text(s.performanceSubtitle),
                  onTap: () => context.pushSettingsScreen(const FluxerPerformanceScreen()),
                ),
              FluxerTile(
                leading: const Icon(Icons.auto_awesome),
                title: Text(s.setupAgain),
                subtitle: Text(s.setupAgainSubtitle),
                onTap: () => openFluxerSetup(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
