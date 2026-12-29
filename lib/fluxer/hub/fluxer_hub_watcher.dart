// FluxerPlayer: Avisos de la cuenta de Fluxer (plan, incidencias, mantenimientos).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/repositories/session_repository.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/app_router.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming.dart';
import '../gaming/fluxer_rewards.dart';
import '../kids/fluxer_kids.dart';
import '../motion/fluxer_medal_drop.dart';
import '../motion/fluxer_motion.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../server_message/fluxer_server_message.dart';
import '../theme/fluxer_themes.dart';
import 'fluxer_companions.dart';
import 'fluxer_direct_paths.dart';
import 'fluxer_hub_client.dart';
import 'fluxer_hub_home.dart';
import 'fluxer_portal.dart';
import 'fluxer_subscription_card.dart' show fluxerManagedAccount;
import '../sound/fluxer_sounds.dart';

class FluxerHubWatcher {
  FluxerHubWatcher._();

  static const _interval = Duration(minutes: 30);
  static const _warnDays = 5;
  static const _planWarnedKey = 'fluxer_plan_warned_day';
  static const _seenMaintenancesKey = 'fluxer_seen_maintenances';
  static const _noticeTimesKey = 'fluxer_notice_times';

  /// Veces que sale un aviso que se va solo, sin que lo lea ni lo cierre.
  static const noticeTimes = 3;
  static const _incidentWarnedKey = 'fluxer_incident_warned_at';
  static const _rewardsToldKey = 'fluxer_rewards_told_';
  static const _incidentEvery = Duration(hours: 6);

  static Timer? _timer;
  static bool _running = false;
  static int _waitingRewards = 0;

  /// Arranca la vigilancia (una sola vez).
  static void start() {
    if (_timer != null) return;
    FluxerDirectPaths.install();
    FluxerHubHome.restore();
    FluxerThemes.restore();
    // Pronto, por si hoy toca otro tema.
    Timer(const Duration(seconds: 2), () => unawaited(FluxerThemes.refresh()));
    // Y otra vez al pasar la medianoche, por si mañana toca otro.
    FluxerThemes.watchDay();
    FluxerRewards.install();
    Timer(const Duration(seconds: 8), check);
    _timer = Timer.periodic(_interval, (_) => check());
  }

  /// Consulta el Hub y enseña lo que toque. No hace nada sin sesión.
  static Future<void> check() async {
    if (_running) return;
    _running = true;
    try {
      if (GetIt.instance<SessionRepository>().activeUserId == null) return;
      if (!await FluxerHubClient.instance.isLinked) return;
      // El inicio (filas y valores por defecto y fijados), al día.
      await FluxerHubHome.refresh();
      await FluxerScreensaverVideos.refresh();
      unawaited(FluxerThemes.refresh());
      final me = await FluxerHubClient.instance.me();
      if (me == null) return;
      // Cuenta Fluxer Kids: modo niños y PIN de adulto, al día.
      await FluxerKids.apply(me);
      // Los servidores acompañantes (otra parte del contenido), al día.
      await FluxerCompanions.sync(me);

      final context = appRouter.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      final s = FluxerStrings.of(context);
      final prefs = await SharedPreferences.getInstance();
      final urls = (me['urls'] as Map?)?.cast<String, dynamic>() ?? const {};

      await _incident(s, prefs, (me['server'] as Map?)?.cast<String, dynamic>());
      await _plan(s, prefs, (me['plan'] as Map?)?.cast<String, dynamic>(), urls['plans'] as String?,
          managed: fluxerManagedAccount(me));
      await showNotices(prefs, (me['app_notices'] as List?) ?? const [], FluxerHubClient.instance.acknowledgeNotice);
      await _rewards(prefs);
    } catch (_) {
      // Un fallo del Hub nunca debe molestar al cliente: se reintenta luego.
    } finally {
      _running = false;
    }
  }

  /// Incidencia en su servidor (FluxerHub la marca al fallar la conexión):
  /// una vez cada [_incidentEvery] mientras dure.
  static Future<void> _incident(FluxerStrings s, SharedPreferences prefs, Map<String, dynamic>? server) async {
    if (server == null || server['incident'] != true) return;
    final last = prefs.getInt(_incidentWarnedKey) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - last < _incidentEvery.inMilliseconds) return;
    await prefs.setInt(_incidentWarnedKey, now);
    await showFluxerNotice(
      title: s.serverIncidentTitle,
      text: s.serverIncident(server['name'] as String? ?? 'tu servidor'),
    );
  }

  static Future<void> _plan(
    FluxerStrings s,
    SharedPreferences prefs,
    Map<String, dynamic>? plan,
    String? plansUrl, {
    bool managed = false,
  }) async {
    if (plan == null) return;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (prefs.getString(_planWarnedKey) == today) return;

    final status = plan['status'] as String? ?? '';
    final endsAt = DateTime.tryParse(plan['ends_at'] as String? ?? '')?.toLocal();
    final renewsAlone = (plan['auto_renew'] as bool? ?? false) &&
        (plan['balance_covers_next_renewal'] as bool? ?? false);

    String? text;
    if (status != 'active') {
      text = managed ? s.managedNoPlanNotice : s.planNotActive(plan['status_label'] as String? ?? status);
    } else if (endsAt != null && !renewsAlone) {
      final days = endsAt.difference(DateTime.now()).inHours / 24;
      if (days <= _warnDays) text = managed ? s.managedEndsSoon(endsAt) : s.planEndsSoon(endsAt, days.ceil());
    }
    if (text == null) return;

    await prefs.setString(_planWarnedKey, today);
    final action = plan['is_trial'] == true ? s.choosePlan : s.renew;
    final renew = await showFluxerCard(
      title: managed ? s.managedTitle : s.planTitle,
      text: text,
      actionLabel: plansUrl == null ? null : action,
      icon: Icons.event_busy_outlined,
    );
    if (renew == true) {
      final context = appRouter.routerDelegate.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        // Portal ya con la sesión iniciada: navegador, o QR en la tele.
        await openFluxerPortal(context, 'plans', title: action);
      }
    }
  }

  /// El Hub avisa al momento: [won], las que acaba de conseguir (0: solo hay
  /// que recargar lo que esté en pantalla); [unseen], todas las que no ha visto.
  static Future<void> rewardsChanged({required int won, required int unseen}) async {
    final owner = FluxerHubClient.activeOwner;
    if (owner == null || !FluxerGaming.enabled) return;
    FluxerRewards.unseen[owner] = unseen;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('$_rewardsToldKey$owner', unseen);
    if (won > 0) _tellRewards(won);
    FluxerRewards.changed.value++;
  }

  /// Sin la conexión directa: pregunta al Hub si hay alguna nueva.
  static Future<void> rewardsCheck() async {
    final owner = FluxerHubClient.activeOwner;
    final before = FluxerRewards.unseen[owner];
    if (owner == null || await FluxerHubClient.instance.me() == null) return;
    await _rewards(await SharedPreferences.getInstance());
    if (FluxerRewards.unseen[owner] != before) FluxerRewards.changed.value++;
  }

  /// Ya las ha visto: la próxima tanda se cuenta desde cero.
  static Future<void> rewardsSeen(String owner) async =>
      (await SharedPreferences.getInstance()).setInt('$_rewardsToldKey$owner', 0);

  /// Pequeño y arriba a la derecha, como los mensajes: no quita el foco.
  /// Con [FluxerGaming.quietInVideo], las de durante un vídeo salen juntas al cerrarlo.
  static void _tellRewards(int count) {
    if (_waitingRewards > 0) {
      _waitingRewards += count;
      return;
    }
    if (GetIt.instance<UserPreferences>().get(FluxerGaming.quietInVideo) && fluxerPlayerOnScreen()) {
      _waitingRewards = count;
      unawaited(fluxerWaitForNoPlayer().then((_) {
        final waited = _waitingRewards;
        _waitingRewards = 0;
        _tellRewards(waited);
      }));
      return;
    }
    final context = appRouter.routerDelegate.navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    final s = FluxerStrings.of(context);
    void plain() => showFluxerServerMessage(header: s.rewardsNewTitle, text: s.rewardsNewText(count), sound: FluxerSound.achievement);
    // Encima de un vídeo, el aviso pequeño de siempre.
    if (!FluxerMotion.on(context) || fluxerPlayerOnScreen()) return plain();
    unawaited(FluxerRewards.load().then((data) {
      final news = data == null ? null : fluxerMedalNews(data, count);
      final overlay = appRouter.routerDelegate.navigatorKey.currentState?.overlay;
      if (news == null || overlay == null || fluxerPlayerOnScreen() || !showFluxerMedal(overlay, news)) plain();
    }, onError: (Object _) => plain()));
  }

  /// Recompensas nuevas (modo Gaming): una vez por cada tanda.
  static Future<void> _rewards(SharedPreferences prefs) async {
    final owner = FluxerHubClient.activeOwner;
    if (owner == null || !FluxerGaming.enabled) return;
    final key = '$_rewardsToldKey$owner';
    final unseen = FluxerRewards.unseen[owner] ?? 0;
    final told = prefs.getInt(key) ?? 0;
    if (unseen != told) await prefs.setInt(key, unseen);
    if (unseen <= told) return;
    _tellRewards(unseen - told);
  }

  /// Avisos globales y mantenimientos. Vienen en `app_notices`: el campo de
  /// antes (`notices`) lo abrían en ventana las versiones viejas y ya va vacío.
  /// El que lee o cierra no vuelve a salir; el que se va solo, a la próxima
  /// consulta (al abrir la app o a los 30 min), hasta [noticeTimes] veces.
  @visibleForTesting
  static Future<void> showNotices(SharedPreferences prefs, List<dynamic> notices, Future<void> Function(int id) acknowledge) async {
    List<String> last50(List<String> list) => list.length > 50 ? list.sublist(list.length - 50) : list;
    for (final raw in notices) {
      if (raw is! Map) continue;
      final key = '${raw['key']}';
      final seen = prefs.getStringList(_seenMaintenancesKey) ?? const <String>[];
      if (seen.contains(key)) continue;
      final title = raw['title'] as String? ?? '';
      final body = (raw['body'] as String? ?? '').trim();
      final result = await showFluxerNotice(title: title, text: body.isEmpty ? title : body);
      if (result == FluxerNoticeResult.notShown) continue;

      // Cada clave, tantas veces como se ha ido sola.
      final times = [...?prefs.getStringList(_noticeTimesKey), key];
      if (result == FluxerNoticeResult.expired && times.where((k) => k == key).length < noticeTimes) {
        await prefs.setStringList(_noticeTimesKey, last50(times));
        continue;
      }
      await prefs.setStringList(_noticeTimesKey, times.where((k) => k != key).toList());

      // El global lo apunta el Hub (vale para todos sus aparatos); el mantenimiento, aquí.
      final id = raw['global_id'];
      if (id is int) {
        await acknowledge(id);
      } else {
        await prefs.setStringList(_seenMaintenancesKey, last50([...seen, key]));
      }
    }
  }
}
