// FluxerPlayer: todo lo que se puede cambiar en un tema, con sus nombres y sus
// valores. Seis cosas a la vista ([basics]) y el resto por apartados.

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/screensaver/screensaver_controller.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_client.dart';
import '../player/fluxer_season_logo.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import 'fluxer_page_transition.dart';
import 'fluxer_theme_colors.dart';
import 'fluxer_theme_options.dart';
import 'fluxer_themes.dart';

typedef FluxerNames = ({FluxerStrings s, AppLocalizations l10n});

/// Un valor que se puede elegir: lo que cambia (null: lo del tema) y cómo se ve.
class FluxerThemeValue {
  const FluxerThemeValue(this.changes, this.label, {this.colors = const [], this.group});

  final Map<String, Object?> changes;
  final String label;

  /// La muestra de color: uno, o dos en diagonal.
  final List<Color> colors;

  /// El título que lleva encima, si empieza un grupo.
  final String? group;
}

class FluxerThemeOption {
  const FluxerThemeOption(this.id, this._name, this.values, this.current, {this.available, this.hint});

  final String id;
  final String Function(FluxerNames n) _name;

  /// Lo que se puede elegir.
  final List<FluxerThemeValue> Function(FluxerNames n) values;

  /// Lo que hay con [look]: opción → valor. Es también lo que se bloquea.
  final Map<String, Object> Function(FluxerThemeLook look) current;
  final bool Function()? available;
  final String Function(FluxerStrings s)? hint;

  String name(FluxerNames n) => _name(n);

  bool get isAvailable => available?.call() ?? true;

  bool get isChanged => FluxerThemes.look != null && _keys.any(FluxerThemes.isChanged);

  Set<String> get _keys => {id, ...current(FluxerThemes.look!).keys};

  FluxerThemeLockState? get lock {
    final look = FluxerThemes.look;
    if (look == null) return null;
    for (final key in _keys) {
      if (FluxerThemes.lockOf(key) case final lock?) return (allThemes: lock.theme.isEmpty, here: lock.here);
    }
    return null;
  }

  /// El que está puesto, de [values]. Null si es uno que no sale en la lista.
  FluxerThemeValue? valueIn(FluxerThemeLook look, FluxerNames n) {
    final now = current(look);
    return values(n).where((v) => v.changes.isNotEmpty && v.changes.entries.every((e) => _same(e.value, now[e.key]))).firstOrNull;
  }

  /// Lo que se lee debajo del nombre.
  String valueName(FluxerThemeLook look, FluxerNames n) => valueIn(look, n)?.label ?? n.s.t('El del tema', "The theme's");

  static bool _same(Object? a, Object? b) => a == b || (a is String && b is String && a.toLowerCase() == b.toLowerCase());

  Future<void> choose(FluxerThemeValue value) => FluxerThemes.setOptions(value.changes);

  /// Lo que hay que cambiar para dejarla como viene en el tema.
  Map<String, Object?> get undoChanges => {for (final key in _keys) if (FluxerThemes.isChanged(key)) key: null};

  Future<void> setLock({required bool allThemes, required bool here}) =>
      FluxerThemes.lock(current(FluxerThemes.look!), allThemes: allThemes, here: here);

  Future<void> unlock() async {
    for (final key in _keys) {
      if (FluxerThemes.lockOf(key) case final lock?) await FluxerThemes.unlock(lock);
    }
  }

  /// Bloquearlo para siempre dejaría lo de una fiesta todo el año.
  bool get isSeasonal =>
      FluxerThemes.isDynamic && !isChanged && const {'seasonalSurprise', 'menuSound', 'screensaver', 'loadingLogo', 'corners', 'decorationCards', 'decorationAvatar', 'base'}.contains(id);
}

typedef FluxerThemeLockState = ({bool allThemes, bool here});

typedef FluxerThemeSection = ({String id, String Function(FluxerStrings s) name, String Function(FluxerStrings s) hint, List<FluxerThemeOption> options});

abstract final class FluxerThemeCatalog {
  static UserPreferences get _prefs => GetIt.instance<UserPreferences>();

  // ── Colores ────────────────────────────────────────────────────────────────

  static const _colors = [
    ('#FFD7263D', 'Rojo', 'Red'),
    ('#FFF0793A', 'Naranja', 'Orange'),
    ('#FFE5B33E', 'Dorado', 'Gold'),
    ('#FF2FB36B', 'Verde', 'Green'),
    ('#FF17B8A6', 'Turquesa', 'Turquoise'),
    ('#FF00A4DC', 'Cian', 'Cyan'),
    ('#FF2F6BFF', 'Azul', 'Blue'),
    ('#FF7B6BFF', 'Morado', 'Purple'),
    ('#FFB79CFF', 'Lila', 'Lilac'),
    ('#FFFF2E92', 'Rosa', 'Pink'),
    ('#FFFFFFFF', 'Blanco', 'White'),
    ('#FF8A93A6', 'Gris', 'Gray'),
  ];

  static const _dark = [
    ('#FF0D0D10', 'Negro', 'Black'),
    ('#FF15233F', 'Azul marino', 'Navy'),
    ('#FF2A3342', 'Pizarra', 'Slate'),
    ('#FF241640', 'Morado oscuro', 'Dark purple'),
    ('#FF3A1220', 'Vino', 'Wine'),
    ('#FF12301F', 'Verde oscuro', 'Dark green'),
    ('#FF33231A', 'Marrón', 'Brown'),
  ];

  static const _bases = [
    ('#FF030617,#FFF1F0FF', 'Fluxer', 'Fluxer'),
    ('#FF000000,#FFFFFFFF', 'Negro', 'Black'),
    ('#FF101215,#FFF2F4F8', 'Grafito', 'Graphite'),
    ('#FF071022,#FFEAF1FF', 'Azul noche', 'Midnight blue'),
    ('#FF120820,#FFF6ECFF', 'Ciruela', 'Plum'),
    ('#FF06140D,#FFEEFBF2', 'Bosque', 'Forest'),
    ('#FF140D08,#FFFFF4E8', 'Café', 'Coffee'),
    ('#FFF3F4F7,#FF16181D', 'Claro', 'Light'),
  ];

  static const _menu = [
    ('gray', 'Gris', 'Gray', 0xFF808080),
    ('black', 'Negro', 'Black', 0xFF000000),
    ('dark_blue', 'Azul oscuro', 'Dark blue', 0xFF003366),
    ('purple', 'Morado', 'Purple', 0xFF6A0DAD),
    ('teal', 'Turquesa', 'Teal', 0xFF008080),
    ('navy', 'Azul marino', 'Navy', 0xFF000080),
    ('charcoal', 'Carbón', 'Charcoal', 0xFF36454F),
    ('brown', 'Marrón', 'Brown', 0xFF8B4513),
    ('dark_red', 'Rojo oscuro', 'Dark red', 0xFF8B0000),
    ('dark_green', 'Verde oscuro', 'Dark green', 0xFF006400),
    ('slate', 'Pizarra', 'Slate', 0xFF708090),
    ('indigo', 'Índigo', 'Indigo', 0xFF4B0082),
  ];

  static FluxerThemeOption _color(String id, String es, String en, Color Function(ThemeSpec t) read, {bool dark = false, bool both = false, String Function(FluxerStrings s)? hint}) =>
      FluxerThemeOption(
        id,
        (n) => n.s.t(es, en),
        (n) => [
          for (final (hex, es, en) in [if (!dark) ..._colors, if (dark || both) ..._dark])
            FluxerThemeValue({id: hex}, n.s.t(es, en), colors: [FluxerThemeColors.decode(hex)!]),
        ],
        (look) => {id: FluxerThemeColors.encode(read(look.spec))},
        hint: hint,
      );

  // ── Las que son un ajuste de la app ────────────────────────────────────────

  static Object _now(FluxerThemeLook look, String key) =>
      look.options[key] as Object? ?? FluxerThemeOptions.encode(key, FluxerThemes.own(() => _prefs.get<dynamic>(FluxerThemeOptions.prefs[key]!)) as Object);

  static FluxerThemeOption _pref(String key, String Function(FluxerNames n) name, List<(Object, String)> Function(FluxerNames n) values, {bool Function()? available}) => FluxerThemeOption(
        key,
        name,
        (n) => [for (final (value, label) in values(n)) FluxerThemeValue({key: value}, label)],
        (look) => {key: _now(look, key)},
        available: available,
      );

  static List<(Object, String)> _yesNo(FluxerNames n) => [(true, n.s.t('Sí', 'Yes')), (false, 'No')];

  static List<(Object, String)> _blur(FluxerNames n) => [
        ('0', n.s.t('Nada', 'None')),
        ('5', n.s.t('Poco', 'A little')),
        ('10', n.s.t('Medio', 'Medium')),
        ('15', n.s.t('Bastante', 'Quite a lot')),
        ('20', n.s.t('Mucho', 'A lot')),
      ];

  static List<(Object, String)> _percent(FluxerNames n, {bool zero = false}) =>
      [for (final v in [100, 80, 60, 40, 20]) (v, '$v %'), if (zero) (0, n.s.t('Transparente', 'Transparent'))];

  // ── Adornos ────────────────────────────────────────────────────────────────

  /// Una pieza: la del tema, ninguna o la de otro tema de los que hay.
  static FluxerThemeOption _piece(String id, String es, String en, {List<String>? keys, bool Function()? available}) {
    final pieces = keys ?? [id];
    String of(FluxerThemeLook look, String key) => '${look.options[key] ?? 'none'}';
    return FluxerThemeOption(
      id,
      (n) => n.s.t(es, en),
      (n) {
        final own = FluxerThemes.look?.theme;
        final seen = <String>{};
        final others = <FluxerThemeValue>[];
        FluxerThemeValue? mine;
        for (final theme in FluxerThemes.all) {
          final set = {for (final key in pieces) key: '${theme.options[key] ?? 'none'}'};
          if (set.values.every((url) => url == 'none')) continue;
          final value = FluxerThemeValue(set, theme == own ? n.s.t('El de este tema', "This theme's") : theme.name);
          if (theme == own) {
            mine = value;
            seen.add('${set.values}');
          } else if (seen.add('${set.values}')) {
            others.add(value);
          }
        }
        return [?mine, FluxerThemeValue({for (final key in pieces) key: 'none'}, n.s.t('Sin él', 'None')), ...others.where((v) => mine == null || !mapEquals(v.changes, mine.changes))];
      },
      (look) => {for (final key in pieces) key: of(look, key)},
      available: available,
    );
  }

  /// Un nombre de la app o un archivo del Hub, que va aparte ([fileKey]).
  static FluxerThemeOption _named(
    String id,
    String fileKey,
    String Function(FluxerNames n) name,
    List<(String, String)> Function(FluxerNames n) names,
    String Function(FluxerThemeLook look) current,
  ) =>
      FluxerThemeOption(
        id,
        name,
        (n) => [
          for (final (value, label) in names(n)) FluxerThemeValue({id: value}, label),
          for (final theme in FluxerThemes.all)
            if (theme.options[fileKey] case final String url when url.startsWith('https://')) FluxerThemeValue({id: url}, n.s.t('El de «${theme.name}»', 'From "${theme.name}"')),
        ],
        (look) => {id: current(look)},
      );

  // ── Todas ──────────────────────────────────────────────────────────────────

  /// Las combinaciones guardadas en el Hub por el usuario, con su nombre.
  static final saved = ValueNotifier<List<({int id, String name, String palette, String? focus})>>(const []);

  static Future<void> loadSaved() async {
    final list = await FluxerHubClient.instance.playerThemes();
    if (list == null) return;
    saved.value = [
      for (final t in list)
        if ((t['id'], t['theme_id']) case (final int id, final String palette)) (id: id, name: '${t['name']}', palette: palette, focus: t['focus'] as String?),
    ];
  }

  static final palette = FluxerThemeOption(
    'palette',
    (n) => n.s.t('Combinación de colores', 'Color scheme'),
    (n) {
      List<Color> swatch(ThemeSpec t) => [t.colors.background, t.colors.accent];
      final own = FluxerThemes.look?.theme;
      final all = FluxerThemes.palettes;
      final stored = saved.value.where((t) => ThemeRegistry.availableThemes.containsKey(t.palette));
      return [
        if (own != null) FluxerThemeValue({'palette': own.spec.id}, n.s.t('La del tema', "The theme's"), colors: swatch(own.spec)),
        for (final (i, t) in stored.indexed)
          FluxerThemeValue(
            {'palette': t.palette, 'focusColor': t.focus},
            t.name,
            colors: swatch(ThemeRegistry.availableThemes[t.palette]!),
            group: i == 0 ? n.s.t('Las que guardaste', 'The ones you saved') : null,
          ),
        for (final (i, t) in all.indexed)
          FluxerThemeValue({'palette': t.id}, fluxerPaletteName(n, t), colors: swatch(t), group: i == 0 ? n.s.t('Todas', 'All') : null),
      ];
    },
    (look) => {
      'palette': look.options['palette'] as String? ?? look.theme.spec.id,
      // Las guardadas llevan también el suyo.
      if (look.over['focusColor'] case final String focus) 'focusColor': focus,
    },
    hint: (s) => s.t('Solo cambia los colores. Los efectos y adornos del tema se quedan.', "Only changes the colors. The theme's effects and ornaments stay."),
  );

  static final accent = _color('accent', 'Color principal', 'Main color', (t) => t.colors.accent,
      hint: (s) => s.t('Lo demás se ajusta solo para que todo combine.', 'Everything else adjusts to match.'));

  static final effect = _pref(
    'seasonalSurprise',
    (n) => n.s.t('Efecto en pantalla', 'Screen effect'),
    (n) => [for (final e in fluxerEffectNames(n.l10n).entries) (e.key, e.value)],
  );

  static final screensaver = FluxerThemeOption(
    'screensaver',
    (n) => n.l10n.screensaver,
    (n) => [
      FluxerThemeValue(const {'screensaver': 'off'}, n.s.t('Apagado', 'Off')),
      FluxerThemeValue(const {'screensaver': 'clock'}, n.s.screensaverName('digital_clock')),
      const FluxerThemeValue({'screensaver': 'moonfin'}, 'Moonfin'),
      if (FluxerScreensaverVideos.categories.isNotEmpty) FluxerThemeValue(const {'screensaver': 'videos'}, n.s.t('Vídeos variados', 'Assorted videos')),
      for (final category in FluxerScreensaverVideos.categories)
        for (final (i, video) in category.videos.indexed) FluxerThemeValue({'screensaver': 'video:${video.youtubeId}'}, video.name, group: i == 0 ? category.name : null),
    ],
    (look) => {'screensaver': look.options['screensaver'] as String? ?? FluxerThemes.own(() => FluxerThemeOptions.encodeScreensaver(_prefs.get))},
    available: () => ScreensaverController.supported,
  );

  static final ornaments = _pref('decoration', (n) => n.s.t('Adornos', 'Ornaments'), (n) => [(true, n.s.t('Sí', 'Yes')), (false, n.s.t('No, ninguno', 'No, none'))]);

  static final sound = _named(
    'menuSound',
    'menuSoundFile',
    (n) => n.s.t('Sonido de los menús', 'Menu sounds'),
    (n) => [('normal', 'Normal'), ('christmas', n.s.t('Campanitas de Navidad', 'Christmas bells')), ('none', n.s.t('Sin sonido', 'No sound'))],
    (look) => look.menuSoundFile ?? look.menuSound.name,
  );

  /// Lo que casi todos quieren cambiar.
  static List<FluxerThemeOption> get basics => [palette, accent, effect, screensaver, ornaments, sound].where((o) => o.isAvailable).toList();

  static final List<FluxerThemeSection> _sections = [
    (
      id: 'colors',
      name: (s) => s.t('Colores', 'Colors'),
      hint: (s) => s.t('Fondo, botones, menú y tarjetas', 'Background, buttons, menu and cards'),
      options: [
        FluxerThemeOption(
          'base',
          (n) => n.s.t('Fondo y letras', 'Background and text'),
          (n) => [
            for (final (value, es, en) in _bases)
              if (FluxerThemeColors.decodeBase(value) case (final background, final text)?) FluxerThemeValue({'base': value}, n.s.t(es, en), colors: [background, text]),
          ],
          (look) => {'base': '${FluxerThemeColors.encode(look.spec.colors.background)},${FluxerThemeColors.encode(look.spec.colors.onBackground)}'},
        ),
        _color('selection', 'Color de selección', 'Selection color', (t) => t.borders.focusBorder.color),
        _color('accent2', 'Segundo color', 'Second color', (t) => t.colors.accentSecondary),
        _color('button', 'Botones', 'Buttons', (t) => t.colors.buttonNormal, both: true),
        FluxerThemeOption(
          'navbarColor',
          (n) => n.s.t('Color del menú', 'Menu color'),
          (n) => [for (final (value, es, en, color) in _menu) FluxerThemeValue({'navbarColor': value}, n.s.t(es, en), colors: [Color(color)])],
          (look) => {'navbarColor': _now(look, 'navbarColor')},
        ),
        _pref('navbarOpacity', (n) => n.s.t('Opacidad del menú', 'Menu opacity'), (n) => _percent(n, zero: true)),
        _color('card', 'Tarjetas y ventanas', 'Cards and windows', (t) => t.colors.card, dark: true),
      ],
    ),
    (
      id: 'moreColors',
      name: (s) => s.t('Más colores', 'More colors'),
      hint: (s) => s.t('Barra de reproducción, etiquetas y avisos', 'Playback bar, badges and notices'),
      options: [
        _color('progress', 'Barra de reproducción', 'Playback bar', (t) => t.colors.rangeProgress),
        _color('input', 'Casillas de escribir', 'Text boxes', (t) => t.colors.inputBackground, dark: true),
        _color('badgeSeen', 'Etiqueta de vistos', 'Watched badge', (t) => t.colors.badgeWatched),
        _color('badgeNew', 'Etiqueta de sin ver', 'Unwatched badge', (t) => t.colors.badgeUnplayed),
        _color('badgeMovie', 'Etiqueta de película', 'Movie badge', (t) => t.semantic.mediaTypeBadgeMovie),
        _color('badgeShow', 'Etiqueta de serie', 'Show badge', (t) => t.semantic.mediaTypeBadgeShow),
        _color('statusOk', 'Aviso de disponible', 'Available notice', (t) => t.semantic.statusAvailable),
        _color('statusWait', 'Aviso de pendiente', 'Pending notice', (t) => t.semantic.statusPending),
        _color('statusError', 'Aviso de error', 'Error notice', (t) => t.semantic.statusError),
      ],
    ),
    (
      id: 'shape',
      name: (s) => s.t('Forma y letra', 'Shape and font'),
      hint: (s) => s.t('Esquinas, bordes, brillo y letra', 'Corners, borders, glow and font'),
      options: [
        FluxerThemeOption(
          'radius',
          (n) => n.s.t('Esquinas', 'Corners'),
          (n) => [
            FluxerThemeValue(const {'radius': 'none'}, n.s.t('Rectas', 'Square')),
            FluxerThemeValue(const {'radius': 'small'}, n.s.t('Poco redondas', 'Slightly rounded')),
            FluxerThemeValue(const {'radius': 'medium'}, n.s.t('Redondas', 'Rounded')),
            FluxerThemeValue(const {'radius': 'large'}, n.s.t('Muy redondas', 'Very rounded')),
          ],
          (look) => {'radius': switch (look.spec.borders.cardRadius.topLeft.x) { < 2 => 'none', < 7 => 'small', < 15 => 'medium', _ => 'large' }},
        ),
        FluxerThemeOption(
          'borders',
          (n) => n.s.t('Bordes', 'Borders'),
          (n) => [
            FluxerThemeValue(const {'borders': 'none'}, n.s.t('Sin bordes', 'No borders')),
            FluxerThemeValue(const {'borders': 'thin'}, n.s.t('Finos', 'Thin')),
            FluxerThemeValue(const {'borders': 'thick'}, n.s.t('Gruesos', 'Thick')),
          ],
          (look) => {
            'borders': switch (look.spec.borders.cardBorder) {
              final side when side.width < .1 || side.color.a < .02 || side.style == BorderStyle.none => 'none',
              final side when side.width < 1.6 => 'thin',
              _ => 'thick',
            },
          },
        ),
        FluxerThemeOption(
          'glow',
          (n) => n.s.t('Brillo al seleccionar', 'Glow on selection'),
          (n) => [FluxerThemeValue(const {'glow': true}, n.s.t('Sí', 'Yes')), const FluxerThemeValue({'glow': false}, 'No')],
          (look) => {'glow': look.spec.borders.focusGlow.isNotEmpty},
        ),
        FluxerThemeOption(
          'font',
          (n) => n.s.t('Tipo de letra', 'Font'),
          (n) => [
            for (final font in FluxerThemeColors.fonts) FluxerThemeValue({'font': font}, const {'ArchivoNarrow': 'Archivo Narrow', 'NeonPulseBody': 'Neon Pulse', 'Jersey10': 'Jersey 10'}[font] ?? font),
          ],
          (look) => {'font': look.options['font'] as String? ?? look.spec.bodyFontFamily ?? look.spec.fontFamily ?? 'Roboto'},
        ),
      ],
    ),
    (
      id: 'motion',
      name: (s) => s.t('Movimiento y fondo', 'Motion and background'),
      hint: (s) => s.t('Transiciones, desenfoque y negro puro', 'Transitions, blur and pure black'),
      options: [
        _pref('cardFocusExpansion', (n) => n.s.t('La carátula seleccionada crece', 'The selected cover grows'), _yesNo, available: () => !PlatformDetection.useMobileUi),
        _pref('pageTransition', (n) => n.s.pageTransition, (n) => [for (final v in FluxerPageTransition.values) (v.name, v.label(n.s))]),
        _pref('pageTransitionSpeed', (n) => n.s.t('Velocidad de la transición', 'Transition speed'), (n) => [
              (PageTransitionSpeed.slow.name, n.s.t('Lenta', 'Slow')),
              (PageTransitionSpeed.medium.name, 'Normal'),
              (PageTransitionSpeed.fast.name, n.s.t('Rápida', 'Fast')),
            ]),
        _pref('browsingBlur', (n) => n.s.t('Desenfoque del fondo', 'Background blur'), _blur),
        _pref('detailsScreenBlur', (n) => n.s.t('Desenfoque en la ficha', 'Blur on the title page'), _blur),
        _pref('oledMode', (n) => n.s.t('Negro puro (pantallas OLED)', 'Pure black (OLED screens)'), (n) => [
              (OledMode.off.name, 'No'),
              (OledMode.subtle.name, n.l10n.oledModeSubtle),
              (OledMode.vivid.name, n.l10n.oledModeVivid),
            ]),
      ],
    ),
    (
      id: 'effects',
      name: (s) => s.t('Efectos', 'Effects'),
      hint: (s) => s.t('Cantidad, tamaño y efecto al tocar', 'Amount, size and tap effect'),
      options: [
        _pref('seasonalDensity', (n) => n.s.t('Cantidad de efecto', 'Effect amount'), (n) => [
              (UserPreferences.seasonalDensityLight, n.s.t('Poca', 'Low')),
              (UserPreferences.seasonalDensityNormal, 'Normal'),
              (UserPreferences.seasonalDensityHeavy, n.s.t('Mucha', 'High')),
            ]),
        _pref('sakuraSize', (n) => n.s.t('Tamaño de los pétalos (Sakura)', 'Petal size (Sakura)'), (n) => [
              ('small', n.s.t('Pequeños', 'Small')),
              ('normal', n.s.t('Normales', 'Normal')),
              ('large', n.s.t('Grandes', 'Large')),
              ('super', n.s.t('Supergrandes', 'Extra large')),
              ('ultra', n.s.t('Ultragrandes', 'Ultra large')),
              ('giant', n.s.t('Gigantes', 'Giant')),
            ]),
        _pref('seasonalFollower', (n) => n.s.t('Una pieza sigue lo que eliges', 'One piece follows your selection'), _yesNo, available: () => !PlatformDetection.useMobileUi),
        FluxerThemeOption(
          'tapEffect',
          (n) => n.s.t('Efecto al tocar o hacer clic', 'Tap or click effect'),
          (n) => [
            for (final (value, es, en) in const [
              ('none', 'Ninguno', 'None'),
              ('sparks', 'Chispas', 'Sparks'),
              ('hearts', 'Corazones', 'Hearts'),
              ('stars', 'Estrellas', 'Stars'),
              ('petals', 'Pétalos', 'Petals'),
              ('leaves', 'Hojas', 'Leaves'),
              ('snow', 'Copos', 'Snowflakes'),
              ('confetti', 'Confeti', 'Confetti'),
              ('bubbles', 'Burbujas', 'Bubbles'),
            ])
              FluxerThemeValue({'tapEffect': value}, n.s.t(es, en)),
          ],
          (look) => {'tapEffect': '${look.options['tapEffect'] ?? 'none'}'},
          available: () => !PlatformDetection.isTV,
        ),
      ],
    ),
    (
      id: 'ornaments',
      name: (s) => s.t('Cada adorno', 'Each ornament'),
      hint: (s) => s.t('Esquinas, carátulas, avatar, iconos y logo', 'Corners, covers, avatar, icons and logo'),
      options: [
        FluxerThemeOption(
          'decorationSize',
          (n) => n.s.t('Tamaño de los adornos', 'Ornament size'),
          (n) => [
            FluxerThemeValue(const {'decorationSize': 'small'}, n.s.t('Pequeños', 'Small')),
            FluxerThemeValue(const {'decorationSize': 'medium'}, n.s.t('Medianos', 'Medium')),
            FluxerThemeValue(const {'decorationSize': 'large'}, n.s.t('Grandes', 'Large')),
          ],
          (look) => {'decorationSize': '${look.options['decorationSize'] ?? 'medium'}'},
        ),
        FluxerThemeOption(
          'decorationOpacity',
          (n) => n.s.t('Intensidad de los adornos', 'Ornament intensity'),
          (n) => [for (final (value, label) in _percent(n)) FluxerThemeValue({'decorationOpacity': value}, label)],
          (look) => {'decorationOpacity': look.options['decorationOpacity'] as Object? ?? 100},
        ),
        _piece('corners', 'Esquinas y tira de arriba', 'Corners and top strip', keys: const ['decorationLeft', 'decorationRight', 'decorationTop']),
        _piece('decorationCards', 'Carátulas', 'Covers'),
        _piece('decorationAvatar', 'Adorno del avatar', 'Avatar ornament'),
        _piece('decorationAvatarFrame', 'Aro del avatar', 'Avatar ring'),
        _piece('decorationFocus', 'Pegatina de la carátula seleccionada', 'Sticker on the selected cover'),
        _piece('decorationMenuIcons', 'Iconos del menú', 'Menu icons'),
        _piece('decorationLogo', 'Logo de FluxerPlayer', 'FluxerPlayer logo'),
        _piece('decorationCursor', 'Flecha del ratón', 'Mouse pointer', available: () => kIsWeb || PlatformDetection.isDesktop),
      ],
    ),
    (
      id: 'loading',
      name: (s) => s.t('Pantalla de carga', 'Loading screen'),
      hint: (s) => s.t('Logo, tamaño, sitio y velocidad', 'Logo, size, place and speed'),
      options: [
        _named(
          'loadingLogo',
          'loadingLogoImage',
          (n) => n.s.t('Logo de carga', 'Loading logo'),
          (n) => [
            ('normal', 'Normal'),
            for (final logo in FluxerSeasonLogo.values)
              (
                logo.name,
                switch (logo) {
                  FluxerSeasonLogo.christmas => n.s.t('Navidad', 'Christmas'),
                  FluxerSeasonLogo.kings => n.s.t('Reyes', 'Epiphany'),
                  FluxerSeasonLogo.valentine => n.s.t('San Valentín', "Valentine's Day"),
                  FluxerSeasonLogo.carnival => n.s.t('Carnaval', 'Carnival'),
                  FluxerSeasonLogo.easter => n.s.t('Pascua', 'Easter'),
                  FluxerSeasonLogo.spring => n.s.t('Primavera', 'Spring'),
                  FluxerSeasonLogo.santJoan => 'Sant Joan',
                  FluxerSeasonLogo.summer => n.s.t('Verano', 'Summer'),
                  FluxerSeasonLogo.halloween => 'Halloween',
                  FluxerSeasonLogo.autumn => n.s.t('Otoño', 'Autumn'),
                }
              ),
          ],
          (look) => look.loadingLogoImage ?? look.loadingLogo?.name ?? 'normal',
        ),
        _pref('loadingAnimationSize', (n) => n.s.t('Tamaño', 'Size'), (n) => [
              ('thumbnail', n.l10n.loadingAnimationSizeThumbnail),
              ('small', n.l10n.loadingAnimationSizeSmall),
              ('medium', n.l10n.loadingAnimationSizeMedium),
              ('large', n.l10n.loadingAnimationSizeLarge),
            ]),
        _pref('loadingAnimationPosition', (n) => n.s.t('Sitio', 'Place'), (n) => [
              ('middle', n.l10n.loadingAnimationPositionMiddle),
              ('topLeft', n.l10n.loadingAnimationPositionTopLeft),
              ('topCenter', n.l10n.loadingAnimationPositionTopCenter),
              ('topRight', n.l10n.loadingAnimationPositionTopRight),
              ('middleLeft', n.l10n.loadingAnimationPositionMiddleLeft),
              ('middleRight', n.l10n.loadingAnimationPositionMiddleRight),
              ('bottomLeft', n.l10n.loadingAnimationPositionBottomLeft),
              ('bottomCenter', n.l10n.loadingAnimationPositionBottomCenter),
              ('bottomRight', n.l10n.loadingAnimationPositionBottomRight),
              ('bouncing', n.l10n.loadingAnimationPositionBouncing),
            ]),
        _pref('loadingAnimationSpeed', (n) => n.s.t('Velocidad', 'Speed'), (n) => [
              ('slow', n.l10n.loadingAnimationSpeedSlow),
              ('moderate', n.l10n.loadingAnimationSpeedModerate),
              ('fast', n.l10n.loadingAnimationSpeedFast),
              ('ultra', n.l10n.loadingAnimationSpeedUltra),
            ]),
      ],
    ),
  ];

  static List<FluxerThemeSection> get sections => [
        for (final section in _sections)
          (id: section.id, name: section.name, hint: section.hint, options: section.options.where((o) => o.isAvailable).toList()),
      ];

  static Iterable<FluxerThemeOption> get all => [...basics, for (final section in sections) ...section.options];

  /// La de una clave suelta, para la lista de lo bloqueado.
  static FluxerThemeOption? ofKey(String key) {
    final id = switch (key) {
      'decorationLeft' || 'decorationRight' || 'decorationTop' => 'corners',
      'focusColor' => 'palette',
      _ => key,
    };
    return all.where((o) => o.id == id).firstOrNull;
  }
}

Map<String, String> fluxerEffectNames(AppLocalizations l10n) => {
      UserPreferences.seasonalNone: l10n.none,
      UserPreferences.seasonalSnow: l10n.snow,
      UserPreferences.seasonalChristmas: l10n.seasonalChristmas,
      UserPreferences.seasonalSakura: 'Sakura',
      UserPreferences.seasonalFireworks: l10n.fireworks,
      UserPreferences.seasonalConfetti: l10n.confetti,
      UserPreferences.seasonalLeaves: l10n.fallingLeaves,
      UserPreferences.seasonalPetals: l10n.seasonalPetals,
      UserPreferences.seasonalFireflies: l10n.seasonalFireflies,
      UserPreferences.seasonalHalloween: l10n.seasonalHalloween,
      UserPreferences.seasonalValentines: l10n.holidayValentines,
      UserPreferences.seasonalEaster: l10n.holidayEaster,
      UserPreferences.seasonalPride: l10n.holidayPride,
      UserPreferences.seasonalLunar: l10n.holidayLunarNewYear,
      UserPreferences.seasonalDiwali: l10n.holidayDiwali,
    };

String fluxerPaletteName(FluxerNames n, ThemeSpec spec) => switch (spec.id) {
      ThemeRegistry.moonfinId => n.l10n.themeMoonfin,
      ThemeRegistry.neonPulseId => n.l10n.themeNeonPulse,
      ThemeRegistry.glassId => n.l10n.themeGlass,
      ThemeRegistry.eightbitHeroId => n.l10n.theme8BitHero,
      ThemeRegistry.fluxerId when FluxerThemes.hasAny => n.s.basicFluxerTheme,
      _ => spec.displayName,
    };
