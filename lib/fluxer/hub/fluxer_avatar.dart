// FluxerPlayer: En las cuentas de Fluxer, la foto de perfil que se cambia desde
// el selector de cuentas es la de Fluxer (la del portal), no solo la de Emby:
// el Hub la pone en todas sus cuentas de Emby. Si se cambiara solo en Emby, el
// Hub la volvería a poner la de Fluxer al siguiente login.

import 'dart:typed_data';

import 'package:server_core/server_core.dart';

import 'fluxer_hub_client.dart';
import 'fluxer_servers.dart';

class FluxerAvatar {
  FluxerAvatar._();

  /// Lo que acepta el Hub (lo demás la app lo convierte a PNG antes).
  static const rules = UserImageUpload(contentTypes: {'image/jpeg', 'image/png'}, maxBytes: 3 * 1024 * 1024);

  /// ¿Esta cuenta es de Fluxer y tiene la app vinculada?
  static Future<bool> handles(String serverId, String userId) async =>
      FluxerServers.contains(serverId) && await FluxerHubClient.instance.hasToken(serverId: serverId, userId: userId);

  static Future<void> upload(String serverId, String userId, Uint8List bytes, String contentType) async {
    final done = await FluxerHubClient.instance.uploadAvatar(bytes, contentType, serverId: serverId, userId: userId);
    if (!done) throw const FluxerHubMessage(null);
  }

  static Future<void> remove(String serverId, String userId) async {
    final done = await FluxerHubClient.instance.removeAvatar(serverId: serverId, userId: userId);
    if (!done) throw const FluxerHubMessage(null);
  }
}
