// FluxerPlayer: Ajustes → FluxerPlayer. Lo que no tiene Moonfin, junto.

import 'package:flutter/material.dart';

import '../../ui/navigation/home_refresh_bus.dart';
import '../../ui/screens/settings/settings_app_bar.dart';
import '../../ui/widgets/adaptive/adaptive_list_section.dart';
import '../../ui/widgets/settings/preference_tiles.dart';
import '../ads/fluxer_banners.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming.dart';
import '../kids/fluxer_kids.dart';
import '../theme/fluxer_page_transition.dart';
import '../theme/fluxer_themes.dart';
import '../widgets/fluxer_date_dialog.dart';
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
              if (FluxerGaming.offered)
                SwitchPreferenceTile(
                  preference: FluxerGaming.preference,
                  title: s.gamingMode,
                  subtitle: s.gamingModeHint,
                  icon: Icons.emoji_events_rounded,
                ),
              if (FluxerGaming.offered)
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
              EnumPreferenceTile<FluxerPageTransition>(
                preference: FluxerPageTransition.preference,
                title: s.pageTransition,
                icon: Icons.animation,
                labelOf: (v) => v.label(s),
              ),
              const _DateTiles(),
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

/// La fecha de nacimiento (para el tema dinámico) y, en las betas, qué día es
/// hoy para probarlo.
class _DateTiles extends StatefulWidget {
  const _DateTiles();

  @override
  State<_DateTiles> createState() => _DateTilesState();
}

class _DateTilesState extends State<_DateTiles> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    FluxerThemes.refresh().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _pick({
    required String title,
    required DateTime? current,
    required DateTime initial,
    required DateTime first,
    required DateTime last,
    required Future<bool> Function(DateTime?) save,
  }) async {
    final s = FluxerStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final choice = await showFluxerDateDialog(
      context,
      title: title,
      initial: current ?? initial,
      first: first,
      last: last,
      canClear: current != null,
    );
    if (choice == null || !mounted) return;
    setState(() => _busy = true);
    final ok = await save(choice.date);
    if (!ok) messenger?.showSnackBar(SnackBar(content: Text(s.hubUnavailable)));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final now = DateTime.now();
    final birthday = FluxerThemes.birthday;
    final testDay = FluxerThemes.testDay;
    return Column(
      children: [
        if (!FluxerKids.isKidsAccount)
          FluxerTile(
            enabled: !_busy,
            leading: const Icon(Icons.cake_outlined),
            title: Text(s.birthday),
            subtitle: Text(birthday == null ? s.birthdayHint : s.dateText(birthday)),
            onTap: () => _pick(
              title: s.birthday,
              current: birthday,
              initial: DateTime(1990),
              first: DateTime(1901),
              last: now,
              save: FluxerThemes.setBirthday,
            ),
          ),
        if (FluxerThemes.canTest)
          FluxerTile(
            enabled: !_busy,
            leading: const Icon(Icons.event_outlined),
            title: Text(s.testDay),
            subtitle: Text(testDay == null ? s.testDayReal : s.dateText(testDay)),
            onTap: () => _pick(
              title: s.testDay,
              current: testDay,
              initial: now,
              first: DateTime(now.year - 1),
              last: DateTime(now.year + 5),
              save: FluxerThemes.setTestDay,
            ),
          ),
      ],
    );
  }
}
