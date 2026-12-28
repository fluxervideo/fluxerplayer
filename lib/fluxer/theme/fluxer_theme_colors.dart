// FluxerPlayer: los colores de un tema Fluxer con lo que ha cambiado el
// usuario. De un color salen los que van con él (el texto encima, el borde,
// el brillo…), para que cambiando solo el principal todo se siga leyendo.

import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:moonfin_design/moonfin_design.dart';

abstract final class FluxerThemeColors {
  /// El id del tema ya mezclado: uno solo, que se sustituye en cada cambio.
  static const mixedId = 'fluxer_personalizado';

  /// Las opciones que cambian el dibujo del tema; las demás son ajustes.
  static const keys = {
    'palette', 'base', 'accent', 'selection', 'accent2', 'button', 'card', //
    'progress', 'input', 'badge', 'badgeNew', 'badgeSeen', 'badgeMovie', 'badgeShow', 'statusOk', 'statusWait', 'statusError',
    'radius', 'borders', 'glow', 'font',
  };

  static const fonts = ['Roboto', 'Montserrat', 'Urbanist', 'ArchivoNarrow', 'Literata', 'NeonPulseBody', 'Jersey10'];

  static final _hex = RegExp(r'^#[0-9A-F]{8}$');

  static String encode(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

  static Color? decode(Object? value) =>
      value is String && _hex.hasMatch(value.toUpperCase()) ? Color(int.parse(value.substring(1), radix: 16)) : null;

  /// «#fondo,#letras».
  static (Color, Color)? decodeBase(Object? value) {
    if (value is! String) return null;
    final parts = value.split(',');
    if (parts.length != 2) return null;
    final (background, text) = (decode(parts[0]), decode(parts[1]));
    return background == null || text == null ? null : (background, text);
  }

  /// Lo que se lee encima de [color].
  static Color on(Color color) => color.computeLuminance() > 0.36 ? const Color(0xFF0B0B0F) : const Color(0xFFFFFFFF);

  /// [theme] con las opciones de [options] que son de dibujo. Sin ninguna, el
  /// mismo tema.
  static ThemeSpec build(ThemeSpec theme, Map<String, dynamic> options, ThemeSpec? Function(String id) palette) {
    if (!options.keys.any(keys.contains)) return theme;
    final from = switch (options['palette']) { final String id => palette(id), _ => null } ?? theme;
    // Copia suelta: se cambia por dentro.
    final json = jsonDecode(jsonEncode(from.toJson())) as Map<String, dynamic>
      ..remove('layout')
      ..remove('screens')
      ..['id'] = mixedId
      ..['displayName'] = theme.displayName;
    final colors = json['colors'] as Map<String, dynamic>;
    final borders = json['borders'] as Map<String, dynamic>;
    final semantic = json['semantic'] as Map<String, dynamic>;
    Color c(String key) => decode(colors[key])!;
    void put(String key, Color value) => colors[key] = encode(value);

    if (decodeBase(options['base']) case (final background, final text)) {
      Color mix(double amount) => Color.lerp(background, text, amount)!;
      put('background', background);
      for (final key in ['onBackground', 'onSurface', 'onButtonNormal']) {
        put(key, text);
      }
      put('surface', mix(.06));
      put('surfaceVariant', mix(.12));
      put('card', mix(.08));
      put('inputBackground', mix(.08));
      put('inputFocused', mix(.14));
      put('inputBorder', mix(.25));
      put('buttonNormal', mix(.16));
      put('buttonDisabled', mix(.08));
      put('onButtonDisabled', mix(.45));
      put('rangeTrack', mix(.25));
      put('seekbarBuffered', mix(.4));
      borders['chipBackground'] = encode(mix(.12));
    }
    if (decode(options['accent']) case final accent?) {
      final old = c('accent');
      for (final part in ['colors', 'borders', 'book', 'textGlow', 'navColorCycle']) {
        if (json[part] case final Object value) json[part] = _swap(value, old, accent);
      }
      // Los de arriba son copias nuevas.
      final recolored = json['colors'] as Map<String, dynamic>;
      colors
        ..clear()
        ..addAll(recolored);
      json['colors'] = colors;
      final edges = json['borders'] as Map<String, dynamic>;
      borders
        ..clear()
        ..addAll(edges);
      json['borders'] = borders;
      put('onAccent', on(accent));
      if (_same(c('buttonFocused'), accent)) put('onButtonFocused', on(accent));
    }
    if (decode(options['accent2']) case final color?) put('accentSecondary', color);
    if (decode(options['button']) case final color?) {
      put('buttonNormal', color);
      put('buttonActive', color);
      put('onButtonNormal', on(color));
    }
    if (decode(options['card']) case final color?) {
      final text = on(color);
      put('card', color);
      put('surface', color);
      put('surfaceVariant', Color.lerp(color, text, .08)!);
      put('onSurface', text);
      borders['chipBackground'] = encode(Color.lerp(color, text, .1)!);
    }
    if (decode(options['progress']) case final color?) {
      put('rangeProgress', color);
      put('rangeThumb', color);
    }
    if (decode(options['input']) case final color?) {
      put('inputBackground', color);
      put('inputFocused', Color.lerp(color, on(color), .08)!);
    }
    if (decode(options['badge']) case final color?) {
      put('badgeBackground', color);
      put('onBadge', on(color));
    }
    if (decode(options['badgeNew']) case final color?) put('badgeUnplayed', color);
    if (decode(options['badgeSeen']) case final color?) put('badgeWatched', color);
    for (final (option, targets) in const [
      ('badgeMovie', ['mediaTypeBadgeMovie']),
      ('badgeShow', ['mediaTypeBadgeShow']),
      ('statusOk', ['statusAvailable']),
      ('statusWait', ['statusRequested', 'statusPending']),
      ('statusError', ['statusError']),
    ]) {
      if (decode(options[option]) case final color?) {
        for (final target in targets) {
          semantic[target] = encode(color);
        }
        if (option == 'statusError') put('error', color);
      }
    }

    if (const {'none': (0, 0), 'small': (4, 4), 'medium': (10, 10), 'large': (20, 999)}[options['radius']] case (final card, final chip)?) {
      borders['cardRadius'] = card;
      borders['chipRadius'] = chip;
    }
    if (const {'none': (0.0, 2.0), 'thin': (1.0, 2.0), 'thick': (2.0, 4.0)}[options['borders']] case (final width, final focus)?) {
      final line = {'color': encode(c('onBackground').withValues(alpha: width == 0 ? 0 : .22)), 'width': width};
      borders['cardBorder'] = line;
      borders['chipBorder'] = {...line};
      borders['focusBorder'] = {...borders['focusBorder'] as Map, 'width': focus};
    }
    if (decode(options['selection']) case final color?) {
      borders['focusBorder'] = {...borders['focusBorder'] as Map, 'color': encode(color)};
      borders['focusGlow'] = [
        for (final glow in borders['focusGlow'] as List) {...glow as Map, 'color': encode(color.withValues(alpha: decode(glow['color'])?.a ?? .5))},
      ];
      put('inputBorderFocused', color);
    }
    if (options['glow'] == false) {
      borders['focusGlow'] = <dynamic>[];
      json
        ..remove('edgeGlow')
        ..remove('textGlow');
    } else if (options['glow'] == true && (borders['focusGlow'] as List).isEmpty) {
      final color = decode((borders['focusBorder'] as Map)['color']) ?? c('accent');
      borders['focusGlow'] = [
        {'color': encode(color.withValues(alpha: .55)), 'blurRadius': 16, 'spreadRadius': 1, 'offsetX': 0, 'offsetY': 0},
      ];
    }
    if (options['font'] case final String font when fonts.contains(font)) {
      json['fontFamily'] = font;
      json['bodyFontFamily'] = font;
    }
    try {
      return ThemeSpec.fromJson(json);
    } catch (_) {
      return theme;
    }
  }

  static bool _same(Color a, Color b) => a.toARGB32() & 0xFFFFFF == b.toARGB32() & 0xFFFFFF;

  /// [value] con el color [from] cambiado por [to], sin tocar la transparencia.
  static Object _swap(Object value, Color from, Color to) => switch (value) {
        final Map<dynamic, dynamic> map => <String, dynamic>{for (final e in map.entries) '${e.key}': e.value == null ? null : _swap(e.value as Object, from, to)},
        final List<dynamic> list => <dynamic>[for (final e in list) _swap(e as Object, from, to)],
        final String text => switch (decode(text)) {
            final color? when _same(color, from) => encode(to.withValues(alpha: color.a)),
            _ => text,
          },
        _ => value,
      };
}
