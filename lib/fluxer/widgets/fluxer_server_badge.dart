// FluxerPlayer: la etiqueta con el nombre de un servidor, del color que tiene
// en FluxerHub. Va junto al título de una fila (fluxer_row_title.dart) y en la
// información del archivo de una ficha; en las tarjetas no sale
// (FluxerFeatures.serverNameOnCards).

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../auth/store/authentication_store.dart';
import '../../data/models/aggregated_item.dart';
import 'fluxer_row_title.dart';

/// El nombre del servidor de [item], o null si no se sabe. Lo que pide solo el
/// servidor activo lleva su dirección en vez de su id.
String? fluxerServerNameOf(AggregatedItem item) {
  final getIt = GetIt.instance;
  if (!getIt.isRegistered<AuthenticationStore>()) return null;
  String bare(String address) => address.replaceFirst(RegExp(r'/+$'), '').toLowerCase();
  final id = bare(item.serverId);
  if (id.isEmpty) return null;
  for (final server in getIt<AuthenticationStore>().getServers()) {
    if (server.id.toLowerCase() == id || bare(server.address) == id) {
      return server.name.trim().isEmpty ? null : server.name;
    }
  }
  return null;
}

class FluxerServerBadge extends StatelessWidget {
  const FluxerServerBadge(this.server, {super.key, this.size = 16});

  /// El nombre completo; se escribe sin el «Fluxer» de delante.
  final String server;

  /// El tamaño de la letra a la que acompaña.
  final double size;

  @override
  Widget build(BuildContext context) {
    final short = server.replaceFirst(RegExp(r'^\s*fluxer\s+', caseSensitive: false), '').trim();
    final color = fluxerServerColor(server) ?? AppColorScheme.accent;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.6, vertical: size * 0.12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size)),
      child: Text(
        short.isEmpty ? server : short,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: size * 0.82,
          fontWeight: FontWeight.w700,
          color: color.computeLuminance() > 0.5 ? Colors.black : Colors.white,
        ),
      ),
    );
  }
}

/// La etiqueta del servidor de [item] sobre lo que diga su archivo, para las
/// fichas que no tienen filas de «etiqueta: valor». Vacía si no se sabe.
class FluxerFileServer extends StatelessWidget {
  const FluxerFileServer(this.item, {super.key, this.size = 14});

  final AggregatedItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final server = fluxerServerNameOf(item);
    if (server == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: FluxerServerBadge(server, size: size),
    );
  }
}
