// FluxerPlayer: en «Mi cuenta Fluxer», elegir entre los títulos conseguidos.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../preference/user_preferences.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_client.dart';
import '../platforms/fluxer_platform_dialogs.dart';
import '../server_message/fluxer_server_message.dart';
import '../widgets/fluxer_sidebar_user_tags.dart';
import 'fluxer_gaming.dart';
import 'fluxer_rewards.dart';

const _gold = Color(0xFFFFC83C);

/// Del usuario activo. Sin modo Gaming o sin ningún título, lo que lleva puesto.
class FluxerTitlePicker extends StatefulWidget {
  const FluxerTitlePicker({super.key});

  @override
  State<FluxerTitlePicker> createState() => _FluxerTitlePickerState();
}

class _FluxerTitlePickerState extends State<FluxerTitlePicker> {
  List<FluxerAchievement> _titles = const [];
  String? _owner;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    FluxerRewards.changed.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    FluxerRewards.changed.removeListener(_reload);
    super.dispose();
  }

  void _reload() => unawaited(_load());

  Future<void> _load() async {
    if (!FluxerGaming.enabled) return;
    final owner = FluxerHubClient.activeOwner;
    final data = await FluxerRewards.load();
    if (!mounted || data == null || owner != FluxerHubClient.activeOwner) return;
    setState(() {
      _owner = owner;
      _titles = [...data.achievements.where((a) => a.owned && a.title != null)];
    });
  }

  Future<void> _choose() async {
    if (_busy) return;
    final s = FluxerStrings.of(context);
    final current = FluxerRewards.equipped.value[_owner]?.titleId;
    // 0: ninguno.
    final picked = await showFluxerOptions<int>(
      context,
      title: s.titlePick,
      selected: current ?? 0,
      options: [(0, s.titleNone, null), for (final a in _titles) (a.id, a.title!, null)],
    );
    if (picked == null || picked == (current ?? 0) || !mounted || _owner != FluxerHubClient.activeOwner) return;
    setState(() => _busy = true);
    try {
      if (!await FluxerRewards.equip({'achievement_id': picked == 0 ? null : picked})) showFluxerServerMessage(text: s.hubUnreachable);
    } on FluxerHubMessage catch (e) {
      showFluxerServerMessage(text: e.message ?? s.hubUnreachable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([GetIt.instance<UserPreferences>(), FluxerRewards.equipped]),
    builder: (context, _) {
      if (!FluxerGaming.enabled || _titles.isEmpty || _owner != FluxerHubClient.activeOwner) {
        return const FluxerAchievementLabel(fontSize: 14, bottomGap: 10);
      }
      final title = FluxerRewards.equipped.value[_owner]?.title;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Flexible(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _gold,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                // Siempre encendido: apagado perdería el foco en la tele.
                onPressed: () => unawaited(_choose()),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    const Icon(Symbols.crown_rounded, size: 18, fill: 1),
                    Flexible(
                      child: FluxerScrollingText(
                        title ?? FluxerStrings.of(context).titlePick,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (_busy)
                      const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    else
                      const Icon(Icons.expand_more_rounded, size: 20),
                  ],
                ),
              ),
            ),
            const FluxerWornBadge(size: 40, startGap: 10),
          ],
        ),
      );
    },
  );
}
