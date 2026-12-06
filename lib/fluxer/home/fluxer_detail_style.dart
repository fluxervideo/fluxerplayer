// FluxerPlayer: una fila del inicio puede fijar desde el Hub con qué estilo
// se abre la página de detalles de lo que se pulsa en ella. Va en la ruta
// (?fluxerDetail=modern), así se mantiene al volver o recargar.

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';

class FluxerDetailStyle {
  FluxerDetailStyle._();

  static const queryKey = 'fluxerDetail';

  static DetailScreenStyle? parse(String? name) =>
      name == null ? null : DetailScreenStyle.values.asNameMap()[name];

  /// [route] con el estilo fijado, si lo hay.
  static String withStyle(String route, DetailScreenStyle? style) {
    if (style == null) return route;
    final uri = Uri.parse(route);
    return uri.replace(queryParameters: {...uri.queryParameters, queryKey: style.name}).toString();
  }

  /// El estilo que toca: el modo niños manda; si no, el fijado o el del cliente.
  static DetailScreenStyle effective(UserPreferences prefs, String? fixed) {
    if (prefs.get(UserPreferences.kidsModeEnabled)) return prefs.effectiveDetailScreenStyle;
    return parse(fixed) ?? prefs.effectiveDetailScreenStyle;
  }
}
