// FluxerPlayer: lo que lleva visto de cada saga, para la barra de su cartel.

import 'package:server_core/server_core.dart';

class FluxerSagaProgress {
  const FluxerSagaProgress(this.watched);

  static const none = FluxerSagaProgress({});

  /// Lo que tiene visto, por «movie:603», «series:1399».
  final Set<String> watched;

  /// Lo visto en [clients]: una sola pregunta por servidor, y no por saga. Null
  /// si alguno no responde: mejor sin barra que con una que mienta.
  static Future<FluxerSagaProgress?> load(Iterable<MediaServerClient> clients) async {
    try {
      final parts = await Future.wait([
        for (final client in clients.toSet())
          client.itemsApi
              .getItems(
                includeItemTypes: const ['Movie', 'Series'],
                recursive: true,
                filters: const ['IsPlayed'],
                fields: 'ProviderIds',
                enableTotalRecordCount: false,
              )
              .timeout(const Duration(seconds: 20)),
      ]);
      return FluxerSagaProgress({
        for (final part in parts)
          for (final item in ((part['Items'] as List?) ?? const []).whereType<Map>())
            if (_tmdb(item) case final id?) '${item['Type'] == 'Series' ? 'series' : 'movie'}:$id',
      });
    } catch (_) {
      return null;
    }
  }

  static String? _tmdb(Map item) {
    for (final MapEntry(:key, :value) in ((item['ProviderIds'] as Map?) ?? const {}).entries) {
      if (key.toString().toLowerCase() == 'tmdb' && '$value'.isNotEmpty) return '$value';
    }
    return null;
  }

  /// De 0 a 100, de lo que puede abrir de [saga]; null si el Hub no lo dice.
  double? percentOf(Map<String, dynamic> saga) {
    final keys = saga['FluxerSagaKeys'];
    if (keys is! List || keys.isEmpty) return null;
    return keys.where((key) => watched.contains('$key')).length * 100 / keys.length;
  }
}
