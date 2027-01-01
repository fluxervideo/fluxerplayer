// FluxerPlayer: Poco espacio en el aparato (Android): menos carátulas guardadas y un aviso que se va solo.

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:path_provider/path_provider.dart';

import '../../platform/device_storage.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/app_router.dart';
import '../../util/platform_detection.dart';
import '../../util/tv_image_cache_stub.dart' if (dart.library.io) '../../util/tv_image_cache_io.dart';
import '../fluxer_strings.dart';
import '../server_message/fluxer_server_message.dart';

abstract final class FluxerLowSpace {
  static const _mb = 1024 * 1024;

  /// Lo que se intenta dejar libre, a costa de las carátulas guardadas.
  static const _keepFree = 300 * _mb;

  /// Por debajo de esto, ya recortadas las carátulas, se avisa.
  static const _warnBelow = 200 * _mb;

  /// Con menos carátulas que esto, Inicio las estaría bajando siempre.
  static const _minCache = 50 * _mb;

  static const _warnEvery = Duration(days: 3);

  /// Que no salga encima del arranque.
  static const _warnDelay = Duration(seconds: 20);

  static final _warnedAt = Preference<int>(key: 'fluxer_low_space_warned_at', defaultValue: 0);

  static bool _waiting = false;

  /// Recorta las carátulas al límite elegido, o a menos si falta sitio.
  static Future<void> sweep(UserPreferences prefs, {bool throttle = false}) async {
    final chosen = prefs.get(UserPreferences.imageCacheLimitMb) * _mb;
    final free = await _free();
    if (free == null || free >= _keepFree) {
      await enforceImageCacheBudget(chosen, throttle: throttle);
      return;
    }
    final used = await imageDiskCacheBytes();
    await enforceImageCacheBudget(budget(chosen: chosen, used: used, free: free), throttle: throttle);
    unawaited(_warn(prefs));
  }

  /// El límite de carátulas, en bytes. [chosen] 0 es «sin límite».
  @visibleForTesting
  static int budget({required int chosen, required int used, required int free}) {
    if (free >= _keepFree) return chosen;
    final room = max(_minCache, used + free - _keepFree);
    return chosen <= 0 ? room : min(chosen, room);
  }

  @visibleForTesting
  static bool shouldWarn({required int? free, required DateTime now, required int warnedAt}) {
    if (free == null || free >= _warnBelow) return false;
    final since = now.difference(DateTime.fromMillisecondsSinceEpoch(warnedAt));
    // En negativo: la tele tenía mal la hora.
    return since.isNegative || since >= _warnEvery;
  }

  static Future<void> _warn(UserPreferences prefs) async {
    if (_waiting) return;
    _waiting = true;
    try {
      await Future<void>.delayed(_warnDelay);
      if (fluxerPlayerOnScreen()) await fluxerWaitForNoPlayer();
      final free = await _free();
      final now = DateTime.now();
      if (!shouldWarn(free: free, now: now, warnedAt: prefs.get(_warnedAt))) return;
      final context = appRouter.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      final s = FluxerStrings.of(context);
      final shown = showFluxerServerMessage(
        header: s.lowSpaceTitle,
        text: s.lowSpaceBody(free! ~/ _mb, tv: PlatformDetection.isTV),
      );
      if (shown) await prefs.set(_warnedAt, now.millisecondsSinceEpoch);
    } catch (_) {
    } finally {
      _waiting = false;
    }
  }

  static Future<int?> _free() async {
    if (!PlatformDetection.isAndroid) return null;
    try {
      return await DeviceStorage.instance.freeBytes((await getTemporaryDirectory()).path);
    } catch (_) {
      return null;
    }
  }
}
