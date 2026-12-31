// FluxerPlayer: con varios servidores, el nombre del servidor de una fila va
// en una etiqueta junto al título (con el color del servidor en FluxerHub) en
// vez de entre paréntesis.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../preference/user_preferences.dart';

const _mark = '⁣';

/// `{"<nombre del servidor>": "#rrggbb"}`, de la respuesta `me` del Hub.
final _colorsPref = Preference<String>(key: 'fluxer_server_colors', defaultValue: '');

UserPreferences? get _prefs =>
    GetIt.instance.isRegistered<UserPreferences>() ? GetIt.instance<UserPreferences>() : null;

/// Guarda los colores del servidor y sus acompañantes (`server` de `me`).
Future<void> fluxerSaveServerColors(Map<String, dynamic>? server) async {
  final prefs = _prefs;
  if (prefs == null || server == null) return;
  final colors = <String, String>{};
  void add(Object? entry) {
    if (entry is Map && entry['name'] is String && entry['color'] is String) {
      colors[entry['name'] as String] = entry['color'] as String;
    }
  }

  add(server);
  for (final c in (server['companions'] as List?) ?? const []) {
    add(c);
  }
  final value = colors.isEmpty ? '' : jsonEncode(colors);
  if (prefs.get(_colorsPref) != value) await prefs.set(_colorsPref, value);
}

/// El color de un servidor en FluxerHub, o null si no tiene.
Color? fluxerServerColor(String serverName) {
  final raw = _prefs?.get(_colorsPref) ?? '';
  if (raw.isEmpty) return null;
  try {
    final hex = (jsonDecode(raw) as Map)[serverName] as String?;
    if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
  } catch (_) {
    return null;
  }
}

/// [title] con el servidor marcado para que se dibuje como etiqueta.
String fluxerTitleWithServer(String title, String serverName) => '$title$_mark$serverName';

/// El título de una fila; si lleva servidor, con su etiqueta.
Widget fluxerRowTitle(
  String title, {
  TextStyle? style,
  int? maxLines,
  TextOverflow? overflow,
}) {
  final i = title.indexOf(_mark);
  if (i < 0) return Text(title, style: style, maxLines: maxLines, overflow: overflow);
  final server = title.substring(i + 1);
  final short = server.replaceFirst(RegExp(r'^\s*fluxer\s+', caseSensitive: false), '').trim();
  final color = fluxerServerColor(server) ?? AppColorScheme.accent;
  final onColor = color.computeLuminance() > 0.5 ? Colors.black : Colors.white;
  final size = style?.fontSize ?? 16;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          title.substring(0, i),
          style: style,
          maxLines: maxLines ?? 1,
          overflow: overflow ?? TextOverflow.ellipsis,
        ),
      ),
      SizedBox(width: size * 0.5),
      Container(
        padding: EdgeInsets.symmetric(horizontal: size * 0.45, vertical: size * 0.12),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(size),
        ),
        child: Text(
          short.isEmpty ? server : short,
          maxLines: 1,
          style: TextStyle(
            fontSize: size * 0.62,
            fontWeight: FontWeight.w700,
            color: onColor,
          ),
        ),
      ),
    ],
  );
}
