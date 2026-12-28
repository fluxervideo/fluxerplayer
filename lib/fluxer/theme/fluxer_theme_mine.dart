// FluxerPlayer: lo que la cuenta tiene en los temas Fluxer: el tema elegido, lo
// que ha cambiado en cada uno y lo que tiene bloqueado. Está en el Hub, igual
// en todos los aparatos; aquí va una copia y, sin conexión, lo que falta por
// mandar. Los cambios viajan como pasos sueltos, para que dos aparatos no se
// pisen.

import 'dart:convert';

typedef FluxerThemeLock = ({String key, Object value, String theme, bool here});

class FluxerThemeMine {
  FluxerThemeMine._(this.choice, this.changes, this.locks);

  /// El tema elegido ('@dynamic' o su id). Null: aún nada.
  String? choice;

  /// {ámbito: {opción: valor}}. El ámbito es el tema, o tema@día en que
  /// empezó si ha entrado por el calendario.
  final Map<String, Map<String, dynamic>> changes;
  final List<FluxerThemeLock> locks;

  /// [json], lo último del Hub (vacío, nada), con [pending] encima.
  factory FluxerThemeMine.read(String json, List<Map<String, dynamic>> pending) {
    final mine = FluxerThemeMine._(null, {}, []);
    try {
      final data = json.isEmpty ? null : jsonDecode(json);
      if (data is Map) {
        mine.choice = data['choice'] as String?;
        // Vacío, PHP puede mandarlo como lista.
        if (data['changes'] case final Map changes) {
          for (final e in changes.entries) {
            if (e.value case final Map values) mine.changes['${e.key}'] = values.cast<String, dynamic>();
          }
        }
        for (final lock in data['locks'] as List? ?? const []) {
          mine.locks.add((key: lock['key'] as String, value: lock['value'] as Object, theme: lock['theme'] as String, here: lock['here'] == true));
        }
      }
    } catch (_) {}
    pending.forEach(mine.apply);
    return mine;
  }

  /// Lo mismo que hace el Hub (PlayerThemeState::apply).
  void apply(Map<String, dynamic> op) {
    final scope = '${op['scope'] ?? ''}';
    final key = '${op['key'] ?? ''}';
    final theme = '${op['theme'] ?? ''}';
    final here = op['here'] == true;
    final value = op['value'];
    switch (op['op']) {
      case 'choice':
        choice = value as String?;
      case 'set':
        if (value == null) {
          changes[scope]?.remove(key);
        } else {
          (changes[scope] ??= {})[key] = value;
        }
      case 'reset':
        changes.remove(scope);
      case 'lock':
        locks
          ..removeWhere((l) => l.key == key && (theme.isEmpty || l.theme == theme) && (!here || l.here))
          ..add((key: key, value: value as Object, theme: theme, here: here));
      case 'unlock':
        locks.removeWhere((l) => l.key == key && l.theme == theme && l.here == here);
    }
  }

  /// El que manda en [key] con el tema [theme]: antes el de este aparato y,
  /// después, el de solo este tema.
  FluxerThemeLock? lockOf(String key, String theme) {
    FluxerThemeLock? found(String theme, bool here) => locks.where((l) => l.key == key && l.theme == theme && l.here == here).firstOrNull;
    return found(theme, true) ?? found('', true) ?? found(theme, false) ?? found('', false);
  }

  /// Lo que hay encima del tema [theme] en el ámbito [scope].
  Map<String, dynamic> over(String scope, String theme) => {
        ...?changes[scope],
        for (final key in {for (final l in locks) l.key})
          if (lockOf(key, theme) case final lock?) key: lock.value,
      };
}
