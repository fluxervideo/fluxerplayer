// FluxerPlayer: los temas exclusivos de Fluxer en la tienda de temas. Salen
// del Hub, en el mismo formato que la tienda normal, y van arriba.

import '../fluxer_config.dart';

class FluxerThemeStore {
  FluxerThemeStore._();

  static const index = '$fluxerHubUrl/api/app/themes/index-v2.json';

  static final _file = RegExp(r'^fluxer/[a-z0-9_-]+\.theme\.json$');

  /// Un tema del Hub (su archivo va en la carpeta `fluxer/`).
  static bool isFluxerFile(String file) => _file.hasMatch(file);

  static String url(String file) => '$fluxerHubUrl/api/app/themes/$file';
}
