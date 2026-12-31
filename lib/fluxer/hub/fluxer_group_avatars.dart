// FluxerPlayer: los avatares de «ver en grupo», del Hub (api/app/group-avatars).

import 'dart:async';

import 'fluxer_hub_client.dart';

typedef FluxerGroupAvatarsAsk = Future<Map<String, String?>?> Function(String groupId, List<String> names);

/// Dice al Hub en qué grupo se está y qué nombres se ven, y guarda los avatares
/// de quien esté en ese mismo grupo con FluxerPlayer. Al servidor no se le pide
/// ninguna lista de usuarios; los demás salen con su inicial.
class FluxerGroupAvatars {
  FluxerGroupAvatars(this._onChange, {FluxerGroupAvatarsAsk? ask}) : _ask = ask ?? FluxerHubClient.instance.groupAvatars;

  /// Quien acaba de entrar puede no haberlo dicho aún al Hub.
  static const retries = [Duration(seconds: 10), Duration(seconds: 30)];

  final void Function() _onChange;
  final FluxerGroupAvatarsAsk _ask;
  Map<String, String?> _urls = const {};
  String? _group;
  String _current = '';
  Timer? _timer;

  static String _keyOf(String name) => name.trim().toLowerCase();

  /// El avatar de [name] si está en el grupo; null sin él o hasta que llegue.
  String? urlFor(String name, {required String? groupId, required List<String> participants}) {
    _show(groupId, participants);
    return participants.any((p) => _keyOf(p) == _keyOf(name)) ? _urls[_keyOf(name)] : null;
  }

  void _show(String? groupId, List<String> participants) {
    final names = participants.where((n) => _keyOf(n).isNotEmpty).take(30).toList();
    final key = groupId == null || groupId.isEmpty || names.isEmpty ? '' : '$groupId|${(names.map(_keyOf).toList()..sort()).join('|')}';
    if (key == _current) return;
    _current = key;
    _timer?.cancel();
    if (groupId != _group) _urls = const {};
    _group = groupId;
    if (key.isNotEmpty) unawaited(_load(key, groupId!, names, 0));
  }

  Future<void> _load(String key, String groupId, List<String> names, int tries) async {
    Map<String, String?>? found;
    try {
      found = await _ask(groupId, names);
    } catch (_) {
      // Sin conexión: iniciales.
    }
    // Ha cambiado el grupo, o la sesión, mientras llegaba.
    if (key != _current) return;
    if (found != null && found.isNotEmpty) {
      _urls = {..._urls, for (final e in found.entries) _keyOf(e.key): e.value};
      _onChange();
    }
    if (tries < retries.length && names.any((n) => !_urls.containsKey(_keyOf(n)))) {
      _timer = Timer(retries[tries], () => unawaited(_load(key, groupId, names, tries + 1)));
    }
  }

  void reset() {
    _timer?.cancel();
    _current = '';
    _group = null;
    _urls = const {};
  }
}
