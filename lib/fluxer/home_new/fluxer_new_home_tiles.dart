// FluxerPlayer: lo que llevan las filas propias del inicio nuevo y cómo se ve.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/settings/settings_side_panel.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/settings/settings_panel.dart';
import '../../ui/widgets/shuffle_overlay.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming.dart';
import '../gaming/fluxer_rewards_screen.dart';
import '../gaming/quiz/fluxer_quiz.dart';
import '../gaming/quiz/fluxer_quiz_screen.dart';
import '../hub/fluxer_account_screen.dart';
import '../hub/fluxer_servers.dart';
import '../libraries/fluxer_libraries_screen.dart';
import '../platforms/fluxer_platforms_screen.dart';
import '../sagas/fluxer_sagas_screen.dart';
import '../topics/fluxer_topics.dart';
import '../topics/fluxer_topics_screen.dart';
import 'fluxer_new_home.dart';
import 'fluxer_new_home_rows.dart';

class FluxerHomeTile {
  const FluxerHomeTile({
    required this.id,
    required this.label,
    required this.open,
    this.icon,
    this.asset,
    this.color = const Color(0xFF2A3B5F),
    this.ink = Colors.white,
    this.subtitle,
    this.progress,
    this.image,
    this.selected = false,
  });

  final String id;
  final String label;
  final void Function(BuildContext context) open;
  final IconData? icon;

  /// Un icono en imagen, en vez de [icon].
  final String? asset;
  final Color color;
  final Color ink;
  final String? subtitle;
  final double? progress;
  final String? image;
  final bool selected;
}

const _gold = Color(0xFFFFC83C);
const _onGold = Color(0xFF33240A);

void Function(BuildContext) _go(String route) => (context) => context.navigateTopLevel(route);

/// Los de una fila, con lo que tenga esta cuenta.
List<FluxerHomeTile> fluxerHomeTiles(BuildContext context, FluxerNewRow row, FluxerNewHomeRows source) {
  final s = FluxerStrings.of(context);
  final l10n = AppLocalizations.of(context);
  final prefs = GetIt.instance<UserPreferences>();
  final fluxer = FluxerServers.activeIsFluxer;
  final mobile = PlatformDetection.useMobileUi;
  final topics = FluxerTopics.available;
  final surprise = prefs.get(UserPreferences.showShuffleButton);
  void openSurprise(BuildContext context) => unawaited(showShuffleOverlay(context));

  FluxerHomeTile tab(FluxerHomeTab tab, String label) => FluxerHomeTile(
        id: tab.name,
        label: label,
        selected: source.tab == tab,
        open: (_) => source.tab = tab,
      );

  return switch (row) {
    FluxerNewRow.tabs => [
        tab(FluxerHomeTab.all, s.newHomeForYou),
        tab(FluxerHomeTab.movies, s.newHomeMovies),
        tab(FluxerHomeTab.series, s.newHomeSeries),
        if (fluxer) FluxerHomeTile(id: 'platforms', label: s.platforms, open: _go(FluxerPlatformsScreen.route)),
        if (fluxer) FluxerHomeTile(id: 'sagas', label: s.sagasRow, open: _go(FluxerSagasScreen.route)),
        FluxerHomeTile(id: 'genres', label: l10n.genres, open: _go(Destinations.allGenres)),
      ],
    FluxerNewRow.buttons => [
        if (!mobile)
          FluxerHomeTile(
            id: 'libraries',
            label: l10n.libraries,
            asset: 'assets/icons/clapperboard.png',
            color: const Color(0xFFFDF6EC),
            ink: const Color(0xFFB81D33),
            open: _go(FluxerLibrariesScreen.route),
          ),
        if (fluxer)
          FluxerHomeTile(
            id: 'platforms',
            label: s.platforms,
            icon: Icons.layers_outlined,
            color: const Color(0xFF1E6FD9),
            open: _go(FluxerPlatformsScreen.route),
          ),
        if (fluxer)
          FluxerHomeTile(
            id: 'sagas',
            label: s.sagasRow,
            icon: Icons.movie_filter_outlined,
            color: const Color(0xFFE6E0FF),
            ink: const Color(0xFF4327A0),
            open: _go(FluxerSagasScreen.route),
          ),
        FluxerHomeTile(
          id: 'genres',
          label: l10n.genres,
          icon: Icons.theater_comedy_outlined,
          color: const Color(0xFF1E8E4F),
          open: _go(Destinations.allGenres),
        ),
        if (topics)
          FluxerHomeTile(
            id: 'topics',
            label: s.topics,
            icon: Icons.grid_view_outlined,
            color: const Color(0xFFC75A0C),
            open: _go(FluxerTopicsScreen.route),
          ),
        if (surprise)
          FluxerHomeTile(
            id: 'surprise',
            label: l10n.shufflePickSurprise,
            icon: Symbols.deployed_code_rounded,
            color: const Color(0xFFD13A7E),
            open: openSurprise,
          ),
        if (!mobile && prefs.get(UserPreferences.showFavoritesButton))
          FluxerHomeTile(
            id: 'favorites',
            label: l10n.favorites,
            icon: Icons.favorite_border_rounded,
            color: const Color(0xFFA31228),
            open: _go(Destinations.allFavorites),
          ),
        if (FluxerGaming.enabled)
          FluxerHomeTile(
            id: 'achievements',
            label: s.myAchievements,
            icon: Icons.emoji_events_outlined,
            color: _gold,
            ink: _onGold,
            open: _go(FluxerRewardsScreen.route),
          ),
        if (FluxerQuiz.offered)
          FluxerHomeTile(
            id: 'quiz',
            label: s.quiz,
            icon: Icons.sports_esports_outlined,
            color: const Color(0xFF8B4BE0),
            open: _go(FluxerQuizScreen.route),
          ),
        FluxerHomeTile(
          id: 'account',
          label: s.myAccount,
          icon: Icons.person_outline_rounded,
          color: const Color(0xFF2A3B5F),
          open: (context) => unawaited(SettingsPanel.open(context, const FluxerAccountScreen())),
        ),
        if (!mobile)
          FluxerHomeTile(
            id: 'settings',
            label: l10n.settings,
            icon: Icons.settings_outlined,
            color: const Color(0xFF15233F),
            open: (context) => unawaited(SettingsPanel.open(context, const SettingsSidePanel())),
          ),
        if (!mobile)
          FluxerHomeTile(
            id: 'usual',
            label: s.usualHome,
            icon: Icons.swap_horiz_rounded,
            color: const Color(0xFF3A3F4B),
            open: (_) => unawaited(FluxerNewHome.toggle()),
          ),
      ],
    FluxerNewRow.cards => [
        if (surprise)
          FluxerHomeTile(
            id: 'surprise',
            label: l10n.shufflePickSurprise,
            subtitle: s.newHomeSurpriseHint,
            icon: Symbols.deployed_code_rounded,
            color: const Color(0xFFC23A72),
            open: openSurprise,
          ),
        if (FluxerGaming.enabled)
          FluxerHomeTile(
            id: 'achievements',
            label: s.myAchievements,
            subtitle: switch (source.achievements) {
              (:final owned, :final total) when total > 0 => s.newHomeProgress(owned, total),
              _ => s.newHomeAchievementsHint,
            },
            progress: switch (source.achievements) {
              (:final owned, :final total) when total > 0 => owned / total,
              _ => null,
            },
            icon: Icons.emoji_events_outlined,
            color: _gold,
            ink: _onGold,
            open: _go(FluxerRewardsScreen.route),
          ),
        if (FluxerQuiz.offered)
          FluxerHomeTile(
            id: 'quiz',
            label: s.quiz,
            subtitle: s.newHomeQuizHint,
            icon: Icons.sports_esports_outlined,
            color: const Color(0xFF7038CC),
            open: _go(FluxerQuizScreen.route),
          ),
      ],
    FluxerNewRow.genres => [
        for (final (i, genre) in source.genres.take(24).indexed)
          FluxerHomeTile(
            id: genre.key,
            label: genre.name,
            icon: _genreIcon(genre.name),
            color: _genreColors[i % _genreColors.length],
            open: (context) => context.push(genre.route()),
          ),
        FluxerHomeTile(
          id: 'all',
          label: s.newHomeAllGenres,
          icon: Icons.grid_view_rounded,
          color: const Color(0xFF3A3F4B),
          open: _go(Destinations.allGenres),
        ),
      ],
    FluxerNewRow.topics => [
        for (final (i, topic) in source.topics.indexed)
          FluxerHomeTile(
            id: '${topic.id}',
            label: topic.name,
            image: topic.cardImage,
            icon: topic.cardImage == null ? topic.subtopics.first.iconData : null,
            color: _genreColors[i % _genreColors.length],
            open: _go('${FluxerTopicsScreen.route}?topic=${topic.id}'),
          ),
      ],
  };
}

const _genreColors = [
  Color(0xFFD7263D),
  Color(0xFFB06F00),
  Color(0xFF5B2A86),
  Color(0xFF1E6FD9),
  Color(0xFFD1408A),
  Color(0xFF8A4B2D),
  Color(0xFF0E8074),
  Color(0xFF3F7F2C),
];

IconData _genreIcon(String name) {
  final genre = name.toLowerCase();
  for (final MapEntry(key: words, value: icon) in _genreIcons.entries) {
    if (words.split('|').any(genre.contains)) return icon;
  }
  return Icons.movie_outlined;
}

const _genreIcons = <String, IconData>{
  'ficci|sci-fi|science fic': Icons.rocket_launch_outlined,
  'acci|action': Icons.local_fire_department_outlined,
  'avent|advent': Icons.explore_outlined,
  'comed': Icons.sentiment_very_satisfied_outlined,
  'terror|horror': Icons.nightlight_outlined,
  'anima|anime': Icons.brush_outlined,
  'document': Icons.public_outlined,
  'famil|infant|kids|children': Icons.family_restroom_outlined,
  'drama': Icons.theater_comedy_outlined,
  'romance|romant': Icons.favorite_border_rounded,
  'crim|policia': Icons.fingerprint_rounded,
  'mister|myster|suspen|thriller|intriga': Icons.search_rounded,
  'music|músic': Icons.music_note_outlined,
  'histor': Icons.account_balance_outlined,
  'guerra|war|bélic|belic': Icons.shield_outlined,
  'fantas': Icons.auto_awesome_outlined,
  'deport|sport': Icons.sports_soccer_outlined,
  'western|oeste': Icons.landscape_outlined,
  'reality|talk|televis|tv': Icons.live_tv_outlined,
};

/// El ancho de cada botón en una fila de [width].
double fluxerHomeTileWidth(
  BuildContext context,
  FluxerNewRow row,
  FluxerHomeTile tile, {
  required int count,
  required double width,
  required double height,
  required double spacing,
}) {
  final share = (width - spacing * (count - 1)) / count;
  switch (row) {
    case FluxerNewRow.tabs:
      final painter = TextPainter(
        text: TextSpan(text: tile.label, style: DefaultTextStyle.of(context).style.merge(_tabStyle(height))),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final text = painter.width;
      painter.dispose();
      return text.ceilToDouble() + height * 0.9;
    case FluxerNewRow.buttons:
      return share.clamp(height * 0.95, height * 1.7);
    case FluxerNewRow.cards:
      return share.clamp(height * 2.7, height * 8);
    case FluxerNewRow.genres:
      return height * 2.3;
    case FluxerNewRow.topics:
      return height * 16 / 9;
  }
}

// La letra sale del alto, que ya cuenta con el tamaño de texto del aparato.
TextStyle _tabStyle(double height) => TextStyle(fontSize: height * 0.36, fontWeight: FontWeight.w600);

/// Uno de los botones: se pulsa con el dedo o el ratón; con el mando, desde la fila.
class FluxerHomeTileView extends StatefulWidget {
  const FluxerHomeTileView({
    super.key,
    required this.row,
    required this.tile,
    required this.width,
    required this.height,
    required this.focused,
    required this.focusColor,
  });

  final FluxerNewRow row;
  final FluxerHomeTile tile;
  final double width;
  final double height;
  final bool focused;
  final Color focusColor;

  @override
  State<FluxerHomeTileView> createState() => _FluxerHomeTileViewState();
}

class _FluxerHomeTileViewState extends State<FluxerHomeTileView> {
  bool _hovered = false;

  FluxerHomeTile get _tile => widget.tile;
  double get _h => widget.height;

  @override
  Widget build(BuildContext context) {
    final tabs = widget.row == FluxerNewRow.tabs;
    final radius = BorderRadius.circular(tabs ? _h / 2 : (_h * 0.16).clamp(10, 18));
    final color = tabs
        ? (_tile.selected ? AppColorScheme.accent : AppColorScheme.onBackground.withValues(alpha: 0.12))
        : _tile.color;
    final lit = widget.focused || _hovered;
    return Semantics(
      button: true,
      selected: tabs ? _tile.selected : null,
      label: _tile.label,
      excludeSemantics: true,
      onTap: () => _tile.open(context),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _tile.open(context),
          child: AnimatedScale(
            scale: lit && !tabs ? 1.04 : 1,
            duration: const Duration(milliseconds: 140),
            child: Container(
              width: widget.width,
              height: _h,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: color, borderRadius: radius),
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: widget.focused ? Border.all(color: widget.focusColor, width: 3) : null,
                color: _hovered && !widget.focused ? Colors.white.withValues(alpha: 0.08) : null,
              ),
              // El tamaño de texto del aparato ya está en el alto.
              child: MediaQuery.withNoTextScaling(
                child: switch (widget.row) {
                  FluxerNewRow.tabs => _tab(color),
                  FluxerNewRow.buttons => _button(),
                  FluxerNewRow.cards => _card(),
                  FluxerNewRow.genres => _genre(),
                  FluxerNewRow.topics => _topic(),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _icon(double size) => switch (_tile.asset) {
        final asset? => Image.asset(asset, width: size, height: size, color: _tile.ink, fit: BoxFit.contain),
        _ => Icon(_tile.icon ?? Icons.movie_outlined, size: size, color: _tile.ink),
      };

  Widget _text(String text, double size, {FontWeight weight = FontWeight.w700, Color? color, int maxLines = 1}) => Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: size, height: 1.2, fontWeight: weight, color: color ?? _tile.ink),
      );

  Widget _tab(Color color) => Center(
        child: Text(
          _tile.label,
          maxLines: 1,
          style: _tabStyle(_h).copyWith(
            color: !_tile.selected
                ? AppColorScheme.onBackground
                : ThemeData.estimateBrightnessForColor(color) == Brightness.dark
                    ? Colors.white
                    : Colors.black,
          ),
        ),
      );

  Widget _button() => Padding(
        padding: EdgeInsets.symmetric(horizontal: _h * 0.05, vertical: _h * 0.1),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _icon(_h * 0.36),
            // El nombre entero, aunque la letra salga algo más pequeña.
            FittedBox(fit: BoxFit.scaleDown, child: Text(_tile.label, maxLines: 1, style: TextStyle(fontSize: _h * 0.15, height: 1.2, fontWeight: FontWeight.w700, color: _tile.ink))),
          ],
        ),
      );

  Widget _card() => Padding(
        padding: EdgeInsets.symmetric(horizontal: _h * 0.2),
        child: Row(
          spacing: _h * 0.17,
          children: [
            _icon(_h * 0.46),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _text(_tile.label, _h * 0.2),
                  if (_tile.subtitle case final subtitle?) _text(subtitle, _h * 0.145, weight: FontWeight.w500, maxLines: _tile.progress == null ? 2 : 1),
                  if (_tile.progress case final progress?)
                    Padding(
                      padding: EdgeInsets.only(top: _h * 0.06),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0, 1),
                          minHeight: _h * 0.06,
                          color: _tile.ink,
                          backgroundColor: _tile.ink.withValues(alpha: 0.2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _genre() => Padding(
        padding: EdgeInsets.symmetric(horizontal: _h * 0.2),
        child: Row(
          spacing: _h * 0.14,
          children: [
            _icon(_h * 0.4),
            Expanded(child: _text(_tile.label, _h * 0.22)),
          ],
        ),
      );

  Widget _topic() => Stack(
        fit: StackFit.expand,
        children: [
          if (_tile.image case final image?)
            BoundedNetworkImage(
              imageUrl: image,
              fit: BoxFit.cover,
              maxWidth: 720,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            )
          else
            Center(child: _icon(_h * 0.34)),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xD9000000)],
                stops: [0.45, 1],
              ),
            ),
          ),
          Positioned(
            left: _h * 0.1,
            right: _h * 0.1,
            bottom: _h * 0.08,
            child: _text(_tile.label, _h * 0.13, color: Colors.white),
          ),
        ],
      );
}

/// Los botones en el móvil: en cuadrícula, todos a la vista.
class FluxerHomeButtonGrid extends StatelessWidget {
  const FluxerHomeButtonGrid({super.key, required this.tiles, required this.width, required this.height, required this.rows});

  final List<FluxerHomeTile> tiles;
  final double width;
  final double height;
  final int rows;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final columns = (tiles.length / rows).ceil();
    final tileWidth = (width - _gap * (columns - 1)) / columns;
    final tileHeight = (height - _gap * (rows - 1)) / rows;
    return SizedBox(
      width: width,
      height: height,
      child: Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (final tile in tiles)
            FluxerHomeTileView(
              key: ValueKey(tile.id),
              row: FluxerNewRow.buttons,
              tile: tile,
              // Sin el redondeo, el último de cada fila podría no caber.
              width: tileWidth - 0.01,
              height: tileHeight,
              focused: false,
              focusColor: Colors.transparent,
            ),
        ],
      ),
    );
  }
}
