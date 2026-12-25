// FluxerPlayer: las fechas del tema dinámico, en Ajustes › Apariencia y en
// Ajustes › FluxerPlayer.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../../preference/user_preferences.dart';
import '../fluxer_strings.dart';
import '../kids/fluxer_kids.dart';
import '../widgets/fluxer_date_dialog.dart';
import '../widgets/fluxer_tile.dart';
import 'fluxer_themes.dart';
import '../sound/fluxer_sounds.dart';

/// La fecha de nacimiento (para el tema dinámico) y, en las betas, qué día es
/// hoy para probarlo.
class FluxerDateTiles extends StatefulWidget {
  const FluxerDateTiles();

  @override
  State<FluxerDateTiles> createState() => _FluxerDateTilesState();
}

class _FluxerDateTilesState extends State<FluxerDateTiles> {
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
    // The settings panel owns this messenger and may have been closed.
    if (!ok && messenger != null && messenger.mounted) {
      FluxerSounds.play(FluxerSound.error);
      messenger.showSnackBar(SnackBar(content: Text(s.hubUnavailable)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    // Sale en dos pantallas: lo que se cambie en una se ve en la otra.
    return ListenableBuilder(listenable: GetIt.instance<UserPreferences>(), builder: (context, _) => _tiles(context));
  }

  Widget _tiles(BuildContext context) {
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
            subtitle: Text(testDay == null ? s.testDayReal : s.testDaySet(s.dateText(testDay))),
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
