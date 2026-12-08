// FluxerPlayer: los vídeos del salvapantallas «Vídeos», por categorías. Los
// manda el Hub y se guardan en el aparato; sin haberlos recibido nunca, los
// que lleva la app.

import 'dart:convert';

import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/user_preferences.dart';
import '../hub/fluxer_hub_client.dart';

typedef FluxerScreensaverVideo = ({String name, String youtubeId});
typedef FluxerScreensaverCategory = ({String id, String name, List<FluxerScreensaverVideo> videos});

class FluxerScreensaverVideos {
  FluxerScreensaverVideos._();

  /// Lo elegido: la categoría (su id) y el vídeo (su id de YouTube). Vacío o
  /// ya quitado del Hub, el primero.
  static final categoryPreference = Preference<String>(key: 'pref_screensaver_fluxer_category', defaultValue: '');
  static final videoPreference = Preference<String>(key: 'pref_screensaver_fluxer_video', defaultValue: '');

  static final _saved = Preference<String>(key: 'fluxer_screensaver_videos', defaultValue: '');

  static const _builtIn = <FluxerScreensaverCategory>[
    (
      id: '1',
      name: 'Hoguera',
      videos: [
        (name: 'Hoguera 1', youtubeId: '54cSgCCPblM'),
        (name: 'Hoguera 2', youtubeId: 'bnWQTWV1qzE'),
        (name: 'Hoguera 3', youtubeId: 'kmythL1LppA'),
        (name: 'Hoguera 4', youtubeId: 'rwj_fFwMI9Y'),
        (name: 'Hoguera navideña', youtubeId: '4bLZnflPC14'),
        (name: 'Hoguera con gato', youtubeId: 'WfrB7rENiI4'),
      ],
    ),
  ];

  static String _parsedFrom = '';
  static List<FluxerScreensaverCategory> _parsed = _builtIn;

  /// Vacío solo si en el Hub no hay ninguno.
  static List<FluxerScreensaverCategory> get categories {
    final raw = GetIt.instance.isRegistered<UserPreferences>() ? GetIt.instance<UserPreferences>().get(_saved) : '';
    if (raw != _parsedFrom) {
      _parsedFrom = raw;
      _parsed = _builtIn;
      if (raw.isNotEmpty) {
        try {
          _parsed = parse(jsonDecode(raw) as List);
        } catch (_) {}
      }
    }
    return _parsed;
  }

  static List<FluxerScreensaverCategory> parse(List raw) => [
        for (final category in raw.whereType<Map>())
          if (_videos(category['videos']) case final videos when videos.isNotEmpty)
            (id: '${category['id']}', name: '${category['name']}', videos: videos),
      ];

  static List<FluxerScreensaverVideo> _videos(Object? raw) => [
        if (raw is List)
          for (final video in raw.whereType<Map>())
            if (video['youtube_id'] case final String id when id.isNotEmpty) (name: '${video['name']}', youtubeId: id),
      ];

  static FluxerScreensaverCategory? category(String id) =>
      categories.where((c) => c.id == id).firstOrNull ?? categories.firstOrNull;

  static FluxerScreensaverVideo? video(String categoryId, String youtubeId) {
    final videos = category(categoryId)?.videos ?? const <FluxerScreensaverVideo>[];
    return videos.where((v) => v.youtubeId == youtubeId).firstOrNull ?? videos.firstOrNull;
  }

  /// Pide los del Hub. Sin Hub, se sigue con lo que había.
  static Future<void> refresh() async {
    final list = await FluxerHubClient.instance.screensaverVideos();
    if (list == null) return;
    final raw = jsonEncode(list);
    final prefs = GetIt.instance<UserPreferences>();
    if (raw != prefs.get(_saved)) await prefs.set(_saved, raw);
  }
}
