// FluxerPlayer: logros y avatares del usuario. Todo viene del Hub (qué hay,
// cómo se gana y qué tiene): la app solo lo enseña y guarda lo que se pone.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../ui/navigation/app_router.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_hub_watcher.dart';
import '../remote/fluxer_direct.dart';
import 'fluxer_gaming.dart';

class FluxerRewardState {
  FluxerRewardState(Map<String, dynamic> json)
      : owned = json['owned'] == true,
        isNew = json['new'] == true,
        wonAt = DateTime.tryParse('${json['earned_at']}')?.toLocal(),
        current = ((json['progress'] as Map?)?['current'] as num?)?.toInt(),
        target = ((json['progress'] as Map?)?['target'] as num?)?.toInt();

  final bool owned;
  final bool isNew;
  final DateTime? wonAt;
  final int? current;
  final int? target;

  double? get progress => target == null || target! <= 0 ? null : ((current ?? 0) / target!).clamp(0.0, 1.0);
}

class FluxerAchievement extends FluxerRewardState {
  FluxerAchievement(super.json)
      : id = (json['id'] as num).toInt(),
        groupId = (json['group_id'] as num?)?.toInt(),
        rarity = json['rarity'] as String?,
        secret = json['secret'] == true,
        name = json['name'] as String?,
        description = json['description'] as String?,
        title = json['title'] as String?,
        imageUrl = json['image_url'] as String?;

  final int id;
  final int? groupId;
  final String? rarity;

  /// Sin conseguir y secreto: no se sabe cuál es.
  final bool secret;
  final String? name;
  final String? description;

  /// El título que da para llevar junto al nombre.
  final String? title;
  final String? imageUrl;
}

class FluxerRewardAvatar extends FluxerRewardState {
  FluxerRewardAvatar(super.json)
      : id = (json['id'] as num).toInt(),
        name = (json['name'] ?? '').toString(),
        how = json['how'] as String?,
        secret = json['secret'] == true,
        source = json['source'] as String?,
        earnedAt = DateTime.tryParse('${json['earned_at']}')?.toLocal(),
        imageUrl = (json['image_url'] ?? '').toString();

  final int id;
  final String name;

  /// Cómo se gana, ya escrito por el Hub. Null: no se gana viendo nada.
  final String? how;

  /// Sin conseguir y secreto: no se sabe cuál es.
  final bool secret;

  /// Cómo lo consiguió: «rule» (viendo), «gift» (bienvenida) o «admin».
  final String? source;
  final DateTime? earnedAt;
  final String imageUrl;
}

/// Lo que lleva puesto.
class FluxerEquipped {
  FluxerEquipped(Map<String, dynamic> json)
      : avatarId = (json['avatar_id'] as num?)?.toInt(),
        titleId = (json['title_id'] as num?)?.toInt(),
        title = json['title'] as String?,
        badge = [
          for (final b in ((json['badges'] as List?) ?? const []).whereType<Map>())
            (id: (b['id'] as num).toInt(), name: '${b['name']}', rarity: b['rarity'] as String?, imageUrl: b['image_url'] as String?, frameUrl: b['frame_url'] as String?),
        ].firstOrNull;

  final int? avatarId;
  final int? titleId;
  final String? title;

  /// Solo una: quien llevaba varias se queda con la primera.
  final ({int id, String name, String? rarity, String? imageUrl, String? frameUrl})? badge;
}

typedef FluxerRewardPack = ({String name, String? description, List<FluxerRewardAvatar> avatars, bool more});

extension FluxerRewardPackCount on FluxerRewardPack {
  int get owned => avatars.where((a) => a.owned).length;

  bool get completed => !more && owned == avatars.length;

  /// Con ocultos sin conseguir, el total no se sabe: «1/??».
  String get count => '$owned/${more ? '??' : avatars.length}';

  double get part => owned / (avatars.length + (more ? 1 : 0));
}

/// Algo conseguido, en «Recompensas».
class FluxerCollectionItem {
  FluxerCollectionItem(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        name = (json['name'] ?? '').toString(),
        detail = json['detail'] as String?,
        imageUrl = json['image_url'] as String?,
        youtubeId = json['youtube_id'] as String?,
        isNew = json['new'] == true,
        earnedAt = DateTime.tryParse('${json['earned_at']}')?.toLocal();

  final int id;
  final String name;

  /// De dónde sale: el pack, el logro…
  final String? detail;
  final String? imageUrl;

  /// El vídeo, si es un salvapantallas.
  final String? youtubeId;
  final bool isNew;
  final DateTime? earnedAt;
}

/// [shape]: «circle» o «wide» (16:9).
typedef FluxerCollectionGroup = ({String type, String name, String shape, List<FluxerCollectionItem> items});

extension FluxerCollectionGroupShape on FluxerCollectionGroup {
  bool get wide => shape == 'wide';
}

class FluxerRewardsData {
  FluxerRewardsData(Map<String, dynamic> json)
      : syncing = json['syncing'] == true,
        equipped = FluxerEquipped(_map(json['equipped'])),
        frames = {for (final r in _list(json['rarities'])) '${r['key']}': r['frame_url'] as String?},
        groups = [for (final g in _list(json['groups'])) (id: (g['id'] as num).toInt(), name: '${g['name']}')],
        achievements = [for (final a in _list(json['achievements'])) FluxerAchievement(a)],
        packs = [
          for (final p in _list(json['packs']))
            (
              name: '${p['name']}',
              description: p['description'] as String?,
              avatars: [for (final a in _list(p['avatars'])) FluxerRewardAvatar(a)],
              more: p['more'] == true,
            ),
        ],
        collection = [
          for (final g in _list(json['collection']))
            (type: '${g['type']}', name: '${g['name']}', shape: '${g['shape']}', items: [for (final i in _list(g['items'])) FluxerCollectionItem(i)]),
        ];

  /// El Hub aún está leyendo lo que ha visto (la primera vez).
  final bool syncing;
  final FluxerEquipped equipped;

  /// El marco de cada rareza.
  final Map<String, String?> frames;
  final List<({int id, String name})> groups;
  final List<FluxerAchievement> achievements;
  /// [FluxerRewardPack.more]: tiene otros ocultos que aún no ha conseguido; no
  /// se dice cuántos.
  final List<FluxerRewardPack> packs;

  /// Solo lo conseguido, por tipos; los vacíos no vienen.
  final List<FluxerCollectionGroup> collection;

  static Map<String, dynamic> _map(Object? value) => value is Map ? value.cast<String, dynamic>() : const {};

  static List<Map<String, dynamic>> _list(Object? value) =>
      value is List ? [for (final v in value.whereType<Map>()) v.cast<String, dynamic>()] : const [];
}

class FluxerRewards {
  FluxerRewards._();

  /// Lo que lleva puesto cada usuario («servidor:usuario»), de lo último que
  /// dijo el Hub: para el menú y la cuenta, sin pedir nada aparte.
  static final equipped = ValueNotifier<Map<String, FluxerEquipped>>(const {});

  /// Recompensas nuevas que aún no ha visto, por usuario.
  static final unseen = <String, int>{};

  /// Sube cuando el Hub dice que han cambiado: las pantallas abiertas vuelven
  /// a pedirlos.
  static final changed = ValueNotifier<int>(0);

  static Timer? _watchedTimer;
  static final List<Timer> _askAgain = [];

  /// Al cerrar un vídeo puede haber visto algo entero.
  static void install() => PlayerRouteObserver.instance.isPlayerActive.addListener(() {
    if (!PlayerRouteObserver.instance.isPlayerActive.value) watchedChanged();
  });

  /// Ha marcado o visto algo: el Hub lo mira ya y, si gana algo, avisa por la
  /// conexión directa. Sin ella (la web), se le pregunta un poco después.
  static void watchedChanged() {
    if (!FluxerGaming.enabled || FluxerHubClient.activeOwner == null) return;
    // Varios seguidos, una vez; y tiempo a que el servidor lo guarde.
    _watchedTimer?.cancel();
    _watchedTimer = Timer(const Duration(seconds: 2), () async {
      if (!await FluxerHubClient.instance.rewardsRefresh() || FluxerDirect.instance.isConnected) return;
      for (final timer in _askAgain) {
        timer.cancel();
      }
      _askAgain
        ..clear()
        ..addAll([
          for (final seconds in const [6, 20]) Timer(Duration(seconds: seconds), () => unawaited(FluxerHubWatcher.rewardsCheck())),
        ]);
    });
  }

  /// Con cada «me» del Hub.
  static void remember(String? owner, Object? json) {
    if (owner == null) return;
    if (json is! Map) {
      if (equipped.value.containsKey(owner)) equipped.value = {...equipped.value}..remove(owner);
      unseen.remove(owner);
      return;
    }
    final map = json.cast<String, dynamic>();
    if (map['unseen'] case final num n) unseen[owner] = n.toInt();
    equipped.value = {...equipped.value, owner: FluxerEquipped(map)};
  }

  @visibleForTesting
  static Future<Map<String, dynamic>?> Function() fetch = () => FluxerHubClient.instance.rewards();

  /// Null sin conexión o sin vincular.
  static Future<FluxerRewardsData?> load() async {
    final owner = FluxerHubClient.activeOwner;
    final json = await fetch();
    if (json == null) return null;
    remember(owner, json['equipped']);
    return FluxerRewardsData(json);
  }

  /// Solo lo que venga en [body] (avatar_id, achievement_id, badges); null lo quita.
  static Future<bool> equip(Map<String, dynamic> body) async {
    final owner = FluxerHubClient.activeOwner;
    final json = await FluxerHubClient.instance.equipReward(body);
    if (json == null) return false;
    remember(owner, json['equipped']);
    return true;
  }

  static Future<void> markSeen() async {
    final owner = FluxerHubClient.activeOwner;
    if (!await FluxerHubClient.instance.rewardsSeen() || owner == null) return;
    unseen[owner] = 0;
    await FluxerHubWatcher.rewardsSeen(owner);
  }
}
