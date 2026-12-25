// FluxerPlayer: lo que comparten las pantallas de logros y de avatares: cargar,
// ponerse algo y lo que sale mientras no hay datos.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../../auth/repositories/session_repository.dart';
import '../../auth/repositories/user_repository.dart';
import '../../auth/store/authentication_store.dart';
import '../../data/services/profile_picture_service.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_client.dart';
import '../server_message/fluxer_server_message.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_rewards.dart';
import '../sound/fluxer_sounds.dart';

mixin FluxerRewardsLoader<T extends StatefulWidget> on State<T> {
  /// Mientras el Hub lee por primera vez lo que ha visto, se vuelve a pedir.
  static const _retryEvery = Duration(seconds: 5);
  static const _maxRetries = 12;

  FluxerRewardsData? rewards;
  bool rewardsFailed = false;
  bool _busy = false;
  int _retries = 0;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    FluxerRewards.changed.addListener(_reload);
    unawaited(_load());
  }

  void _reload() => unawaited(_load());

  @override
  void dispose() {
    FluxerRewards.changed.removeListener(_reload);
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final data = await FluxerRewards.load();
    if (!mounted) return;
    setState(() {
      rewardsFailed = data == null && rewards == null;
      rewards = data ?? rewards;
    });
    if (data == null) return;
    if (data.syncing && _retries++ < _maxRetries) {
      _retry?.cancel();
      _retry = Timer(_retryEvery, () => unawaited(_load()));
    } else if (data.achievements.any((a) => a.isNew) || data.packs.any((p) => p.avatars.any((a) => a.isNew))) {
      unawaited(FluxerRewards.markSeen());
    }
  }

  /// Cierto si el Hub lo ha guardado.
  Future<bool> equipReward(Map<String, dynamic> body, {bool picture = false}) async {
    if (_busy) return false;
    final s = FluxerStrings.of(context);
    setState(() => _busy = true);
    try {
      if (await FluxerRewards.equip(body)) {
        if (picture) await _refreshPicture();
        await _load();
        return true;
      }
      showFluxerServerMessage(text: s.hubUnreachable, sound: FluxerSound.error);
    } on FluxerHubMessage catch (e) {
      showFluxerServerMessage(text: e.message ?? s.hubUnreachable, sound: FluxerSound.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  /// La foto del menú: el Hub la cambia en el servidor, y aquí se vuelve a leer.
  Future<void> _refreshPicture() async {
    final session = GetIt.instance<SessionRepository>();
    final serverId = session.activeServerId;
    final userId = session.activeUserId;
    if (serverId == null || userId == null) return;
    final service = ProfilePictureService(
      GetIt.instance<MediaServerClient>(),
      GetIt.instance<AuthenticationStore>(),
      GetIt.instance<UserRepository>(),
      serverId: serverId,
      userId: userId,
    );
    // Tarda unos segundos en llegar al servidor.
    unawaited(Future<void>.delayed(const Duration(seconds: 4), service.refreshImageTag));
  }

  /// Mientras no hay datos: cargando, o el fallo con «Reintentar».
  Widget rewardsWaiting(FluxerStrings s) => Center(
    child: rewardsFailed
        ? Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              Text(
                s.rewardsFailed,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColorScheme.onBackground),
              ),
              FluxerWizardButton(
                label: s.retry,
                filled: true,
                autofocus: true,
                onPressed: () {
                  setState(() => rewardsFailed = false);
                  unawaited(_load());
                },
              ),
            ],
          )
        : const CircularProgressIndicator(),
  );
}

class FluxerRewardProgress extends StatelessWidget {
  const FluxerRewardProgress(this.state, {super.key, this.compact = false});

  final FluxerRewardState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: state.progress,
        minHeight: compact ? 4 : 8,
        color: AppColorScheme.accent,
        backgroundColor: AppColorScheme.onSurface.withValues(alpha: 0.15),
      ),
    );
    if (compact) return bar;
    return Column(
      children: [
        bar,
        const SizedBox(height: 6),
        Text('${state.current ?? 0} / ${state.target}', style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.75), fontSize: 13)),
      ],
    );
  }
}

/// A gris sin tocar lo transparente.
const _grey = ColorFilter.matrix([
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// Sin conseguir, en gris.
Widget fluxerFaded(FluxerRewardState state, Widget child) => state.owned
    ? child
    : Opacity(
        opacity: 0.45,
        child: ColorFiltered(colorFilter: _grey, child: child),
      );
