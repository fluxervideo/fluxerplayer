// FluxerPlayer: avatares y logros «buscar un texto». Cada búsqueda del
// buscador se manda al Hub, que solo se queda con ella si es el texto de una
// de esas condiciones (y entonces da lo que se gane). El aviso de «has
// conseguido…» llega como cualquier otro: por la conexión directa o, sin
// ella, preguntando al Hub poco después.
//
// Enganche: SearchViewModel._runSearch (search_view_model.dart).

import 'dart:async';

import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_hub_watcher.dart';
import 'fluxer_gaming.dart';

class FluxerSearchRewards {
  FluxerSearchRewards._();

  static String _last = '';

  static void searched(String query) {
    final text = query.trim();
    if (text.isEmpty || text.length > 200 || text == _last) return;
    if (!FluxerGaming.enabled || FluxerHubClient.activeOwner == null) return;
    _last = text;
    unawaited(_send(text));
  }

  static Future<void> _send(String text) async {
    final won = await FluxerHubClient.instance.rewardsSearch(text);
    if (won <= 0) return;
    // Si la conexión directa ya lo ha avisado, esto no lo repite.
    await Future<void>.delayed(const Duration(seconds: 3));
    await FluxerHubWatcher.rewardsCheck();
  }
}
