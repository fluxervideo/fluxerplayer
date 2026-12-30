// FluxerPlayer: «Temáticas»: los grupos y subgrupos del Hub y sus títulos.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/services/media_server_client_factory.dart';
import '../home/fluxer_home_layout.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_hub_home.dart';
import '../hub/fluxer_servers.dart';
import '../sagas/fluxer_sagas.dart';

class FluxerTopic {
  const FluxerTopic({
    required this.id,
    required this.name,
    this.title = '',
    this.description = '',
    this.cardImage,
    this.heroImage,
    this.subtopics = const [],
  });

  final int id;
  final String name;
  final String title;
  final String description;
  final String? cardImage;
  final String? heroImage;

  /// Los que se pueden elegir, «Destacados» el primero si lo tiene.
  final List<FluxerSubtopic> subtopics;

  static FluxerTopic? parse(Map raw) {
    final id = (raw['id'] as num?)?.toInt();
    if (id == null) return null;
    final subtopics = [
      if (raw['featured'] == true) FluxerSubtopic.featured(id),
      for (final sub in ((raw['subtopics'] as List?) ?? const []).whereType<Map>())
        if (sub['id'] case final num subId)
          FluxerSubtopic(
            path: 'subtopics/${subId.toInt()}',
            name: (sub['name'] ?? '').toString(),
            icon: (sub['icon'] ?? '').toString(),
            years: [for (final year in (sub['years'] as List?) ?? const []) ?(year as num?)?.toInt()],
          ),
    ];
    if (subtopics.isEmpty) return null;
    final name = (raw['name'] ?? '').toString();
    final title = (raw['title'] ?? '').toString();
    return FluxerTopic(
      id: id,
      name: name,
      title: title.isEmpty ? name : title,
      description: (raw['description'] ?? '').toString(),
      cardImage: _image(raw['card_image']),
      heroImage: _image(raw['hero_image']),
      subtopics: subtopics,
    );
  }

  static String? _image(Object? url) => url is String && url.isNotEmpty ? url : null;
}

class FluxerSubtopic {
  const FluxerSubtopic({required this.path, required this.name, this.icon = '', this.years = const []})
      : isFeatured = false;

  const FluxerSubtopic.featured(int topicId)
      : path = '$topicId/featured',
        name = '',
        icon = 'star',
        years = const [],
        isFeatured = true;

  /// Dónde están sus títulos en el Hub.
  final String path;
  final String name;
  final String icon;
  final bool isFeatured;

  /// Si va por años (de un premio…), los años, del más reciente al más
  /// antiguo; cada título llega con su `edition`, una vez por año.
  final List<int> years;

  /// Lo que se pide al Hub: con años, cada título con el suyo.
  String get titlesPath => years.isEmpty ? path : '$path?years=1';

  IconData get iconData => _icons[icon] ?? Icons.movie_outlined;

  static const _icons = <String, IconData>{
    'star': Icons.star_rounded,
    'science': Icons.science_rounded,
    'nature': Icons.eco_rounded,
    'history': Icons.account_balance_rounded,
    'space': Icons.public_rounded,
    'technology': Icons.memory_rounded,
    'school': Icons.school_rounded,
    'art': Icons.palette_rounded,
    'crime': Icons.fingerprint_rounded,
    'mafia': Icons.business_center_rounded,
    'drugs': Icons.medication_rounded,
    'search': Icons.search_rounded,
    'ghost': Icons.nightlight_round,
    'alien': Icons.blur_on_rounded,
    'eye': Icons.visibility_rounded,
    'camera': Icons.videocam_rounded,
    'film': Icons.movie_rounded,
    'fire': Icons.local_fire_department_rounded,
    'idea': Icons.lightbulb_rounded,
    'contrast': Icons.contrast_rounded,
    'balance': Icons.balance_rounded,
    'female': Icons.female_rounded,
    'diversity': Icons.diversity_3_rounded,
    'vote': Icons.how_to_vote_rounded,
    'religion': Icons.church_rounded,
    'hand': Icons.pan_tool_rounded,
    'calendar': Icons.calendar_month_rounded,
    'child': Icons.child_care_rounded,
    'tv': Icons.tv_rounded,
    'trophy': Icons.emoji_events_rounded,
    'brush': Icons.brush_rounded,
    'bolt': Icons.bolt_rounded,
    'game': Icons.sports_esports_rounded,
    'face': Icons.face_rounded,
    'castle': Icons.castle_rounded,
    'rocket': Icons.rocket_launch_rounded,
    'book': Icons.menu_book_rounded,
    'quiz': Icons.quiz_rounded,
    'people': Icons.groups_rounded,
    'smile': Icons.sentiment_very_satisfied_rounded,
    'music': Icons.music_note_rounded,
    'sports': Icons.sports_soccer_rounded,
    'food': Icons.restaurant_rounded,
    'travel': Icons.flight_rounded,
    'snow': Icons.ac_unit_rounded,
    'heart': Icons.favorite_rounded,
    'sun': Icons.wb_sunny_rounded,
    'fact': Icons.verified_rounded,
    'surprise': Icons.auto_awesome_rounded,
    'diamond': Icons.diamond_rounded,
  };
}

class FluxerTopics {
  FluxerTopics._();

  /// ¿Sale en el menú? Solo si el Hub tiene alguna que pueda abrir.
  static bool get available => FluxerServers.activeIsFluxer && FluxerHubHome.data?['topics'] == true;

  /// Null si no se han podido leer.
  static Future<List<FluxerTopic>?> load() async {
    final raw = await FluxerHubClient.instance.topics().timeout(const Duration(seconds: 15));
    return raw == null ? null : [for (final topic in raw) ?FluxerTopic.parse(topic)];
  }

  /// Los títulos de un subgrupo, aún sin los datos del servidor. Null si no
  /// se han podido leer.
  static Future<List<Map<String, dynamic>>?> titles(FluxerSubtopic subtopic) =>
      FluxerHubClient.instance.topicTitles(subtopic.titlesPath).timeout(const Duration(seconds: 20));

  /// Los ítems de [titles], en ese orden, cada uno de la primera copia que
  /// puede ver. Lanza si ningún servidor responde.
  static Future<List<AggregatedItem>> items(List<Map<String, dynamic>> titles) async =>
      (await lookup(titles)).nonNulls.toList();

  /// Lo mismo, con null en los que no se han encontrado.
  static Future<List<AggregatedItem?>> lookup(List<Map<String, dynamic>> titles) async {
    final byServer = <String, List<String>>{};
    for (final title in titles) {
      for (final ref in _refs(title)) {
        (byServer[ref.$1] ??= []).add(ref.$2);
      }
    }
    final factory = GetIt.instance<MediaServerClientFactory>();
    final found = <(String, String), AggregatedItem>{};
    Object? error;
    var answered = false;
    await Future.wait([
      for (final MapEntry(key: url, value: ids) in byServer.entries)
        if (FluxerSagas.clientFor(url) case final client?)
          () async {
            try {
              for (final raw in await FluxerHomeLayout.itemsInOrder(client, ids).timeout(const Duration(seconds: 20))) {
                final id = raw['Id'].toString();
                found[(url, id)] = AggregatedItem(id: id, serverId: factory.serverIdOf(client), rawData: raw);
              }
              answered = true;
            } catch (e) {
              error = e;
            }
          }(),
    ]);
    if (!answered && error != null) throw error!;
    return [for (final title in titles) _refs(title).map((ref) => found[ref]).nonNulls.firstOrNull];
  }

  static Iterable<(String, String)> _refs(Map title) => ((title['items'] as List?) ?? const [])
      .whereType<Map>()
      .map((ref) => (ref['server_url'].toString(), ref['item_id'].toString()));
}
