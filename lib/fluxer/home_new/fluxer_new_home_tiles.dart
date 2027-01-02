// FluxerPlayer: los botones del inicio nuevo (los de colores, los grandes, los
// géneros y las temáticas) y cómo se ven.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../group/fluxer_group.dart';
import '../group/fluxer_group_screen.dart';
import '../../data/services/plugin_sync_service.dart';
import '../../data/services/server_messages_service.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/seerr_preferences.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/navigation/home_refresh_bus.dart';
import '../../ui/screens/settings/settings_side_panel.dart';
import '../../ui/screens/watch_party/watch_together_route.dart';
import '../../ui/screens/downloads/downloads_panel.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/downloads_nav_slot.dart';
import '../../ui/widgets/friends_nav_slot.dart';
import '../../ui/widgets/remote_control_dialog.dart';
import '../../ui/widgets/server_messages_dialog.dart';
import '../../ui/widgets/settings/settings_panel.dart';
import '../../ui/widgets/shuffle_overlay.dart';
import '../../ui/widgets/user_menu_dialog.dart';
import '../../util/platform_detection.dart';
import '../../util/signed_in_server_features.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_avatars_screen.dart';
import '../gaming/fluxer_collection_screen.dart';
import '../gaming/fluxer_gaming.dart';
import '../gaming/fluxer_rewards_screen.dart';
import '../gaming/fluxer_rewards_summary_screen.dart';
import '../gaming/quiz/fluxer_quiz.dart';
import '../gaming/quiz/fluxer_quiz_screen.dart';
import '../hub/fluxer_account_screen.dart';
import '../hub/fluxer_servers.dart';
import '../hub/fluxer_speed_test_screen.dart';
import '../performance/fluxer_performance.dart';
import '../performance/fluxer_performance_screen.dart';
import '../libraries/fluxer_libraries_screen.dart';
import '../motion/fluxer_focus_glide.dart';
import '../platforms/fluxer_platforms_screen.dart';
import '../sagas/fluxer_sagas_screen.dart';
import '../topics/fluxer_topics.dart';
import '../topics/fluxer_topics_screen.dart';
import '../universes/fluxer_universes.dart';
import '../universes/fluxer_universes_screen.dart';
import 'fluxer_home_arrange.dart';
import 'fluxer_home_gear.dart';
import 'fluxer_home_me.dart';
import 'fluxer_new_home_rows.dart';

/// Qué forma tiene un botón.
enum FluxerTileKind { button, card, me, genre, topic }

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
}

const _gold = Color(0xFFFFC83C);
const _onGold = Color(0xFF33240A);

void Function(BuildContext) _go(String route) => (context) => context.navigateTopLevel(route);

/// La lista de todo lo del menú: de aquí salen la barra de arriba, los botones
/// y el menú del avatar.
abstract final class FluxerHomeLinks {
  static void _panel(BuildContext context, Widget panel) => unawaited(SettingsPanel.open(context, panel));

  static UserPreferences get _prefs => GetIt.instance<UserPreferences>();

  static FluxerHomeTile search(BuildContext context) => FluxerHomeTile(
        id: 'search',
        label: AppLocalizations.of(context).search,
        icon: Icons.search_rounded,
        open: _go(Destinations.search),
      );

  static FluxerHomeTile? favorites(BuildContext context) => !_prefs.get(UserPreferences.showFavoritesButton)
      ? null
      : FluxerHomeTile(
          id: 'favorites',
          label: AppLocalizations.of(context).favorites,
          icon: Icons.favorite_border_rounded,
          color: const Color(0xFFA31228),
          open: _go(Destinations.allFavorites),
        );

  static FluxerHomeTile settings(BuildContext context) => FluxerHomeTile(
        id: 'settings',
        label: AppLocalizations.of(context).settings,
        icon: Icons.settings_outlined,
        color: const Color(0xFF15233F),
        open: (context) => _panel(context, const SettingsSidePanel()),
      );

  /// La rueda de la barra y el botón de abajo: antes, el menú corto.
  static FluxerHomeTile gear(BuildContext context) => FluxerHomeTile(
        id: 'settings',
        label: AppLocalizations.of(context).settings,
        icon: Icons.settings_outlined,
        color: const Color(0xFF15233F),
        open: (context) => unawaited(showFluxerHomeGear(context)),
      );

  static FluxerHomeTile? group(BuildContext context) => !FluxerGroup.offered
      ? null
      : FluxerHomeTile(
          id: 'group',
          label: FluxerStrings.of(context).group,
          icon: Icons.groups_outlined,
          color: const Color(0xFF1F8A4C),
          open: _go(FluxerGroupScreen.route),
        );

  static FluxerHomeTile libraries(BuildContext context) => FluxerHomeTile(
        id: 'libraries',
        label: AppLocalizations.of(context).libraries,
        asset: 'assets/icons/clapperboard.png',
        color: const Color(0xFFFDF6EC),
        ink: const Color(0xFFB81D33),
        open: _go(FluxerLibrariesScreen.route),
      );

  static FluxerHomeTile? platforms(BuildContext context) => !FluxerServers.activeIsFluxer
      ? null
      : FluxerHomeTile(
          id: 'platforms',
          label: FluxerStrings.of(context).platforms,
          icon: Icons.layers_outlined,
          color: const Color(0xFF1E6FD9),
          open: _go(FluxerPlatformsScreen.route),
        );

  static FluxerHomeTile? sagas(BuildContext context) => !FluxerServers.activeIsFluxer
      ? null
      : FluxerHomeTile(
          id: 'sagas',
          label: FluxerStrings.of(context).sagasRow,
          icon: Icons.movie_filter_outlined,
          color: const Color(0xFFE6E0FF),
          ink: const Color(0xFF4327A0),
          open: _go(FluxerSagasScreen.route),
        );

  static FluxerHomeTile? universes(BuildContext context) => !FluxerUniverses.available
      ? null
      : FluxerHomeTile(
          id: 'universes',
          label: FluxerStrings.of(context).universes,
          icon: Icons.public_rounded,
          color: const Color(0xFF0B6E7F),
          open: _go(FluxerUniversesScreen.route),
        );

  static FluxerHomeTile genres(BuildContext context) => FluxerHomeTile(
        id: 'genres',
        label: AppLocalizations.of(context).genres,
        icon: Icons.theater_comedy_outlined,
        color: const Color(0xFF1E8E4F),
        open: _go(Destinations.allGenres),
      );

  static FluxerHomeTile? topics(BuildContext context) => !FluxerTopics.available
      ? null
      : FluxerHomeTile(
          id: 'topics',
          label: FluxerStrings.of(context).topics,
          icon: Icons.grid_view_outlined,
          color: const Color(0xFFC75A0C),
          open: _go(FluxerTopicsScreen.route),
        );

  static FluxerHomeTile? surprise(BuildContext context) => !_prefs.get(UserPreferences.showShuffleButton)
      ? null
      : FluxerHomeTile(
          id: 'surprise',
          label: AppLocalizations.of(context).shufflePickSurprise,
          subtitle: FluxerStrings.of(context).newHomeSurpriseHint,
          icon: Symbols.deployed_code_rounded,
          color: const Color(0xFFC23A72),
          open: (context) => unawaited(showShuffleOverlay(context)),
        );

  /// Las dos grandes.
  static List<FluxerHomeTile> cards(BuildContext context, FluxerNewHomeModel model) {
    final s = FluxerStrings.of(context);
    final number = MaterialLocalizations.of(context).formatDecimal;
    return [
      ?surprise(context),
      if (FluxerQuiz.offered)
        FluxerHomeTile(
          id: 'quiz',
          label: s.quiz,
          subtitle: switch (model.dailyScore) {
            final score? => s.newHomeDaily(number(score)),
            null => s.newHomeQuizHint,
          },
          icon: Icons.sports_esports_outlined,
          color: const Color(0xFF7038CC),
          open: _go(FluxerQuizScreen.route),
        ),
    ];
  }

  /// Avatar y logros: lo que lleva puesto y a dónde se va desde aquí.
  static List<FluxerHomeTile> profile(BuildContext context, FluxerNewHomeModel model) {
    final s = FluxerStrings.of(context);
    return [
      FluxerHomeTile(id: 'me', label: '', color: const Color(0xFF15233F), open: _go(FluxerRewardsSummaryScreen.route)),
      FluxerHomeTile(
        id: 'achievements',
        label: s.myAchievements,
        subtitle: switch (model.achievements) {
          (:final owned, :final total) when total > 0 => s.newHomeProgress(owned, total),
          _ => s.newHomeAchievementsHint,
        },
        progress: switch (model.achievements) {
          (:final owned, :final total) when total > 0 => owned / total,
          _ => null,
        },
        icon: Icons.emoji_events_outlined,
        color: _gold,
        ink: _onGold,
        open: _go(FluxerRewardsScreen.route),
      ),
      FluxerHomeTile(
        id: 'avatars',
        label: s.myAvatars,
        subtitle: s.newHomeAvatarsHint,
        icon: Icons.face_rounded,
        color: const Color(0xFF1E6FD9),
        open: _go(FluxerAvatarsScreen.route),
      ),
      FluxerHomeTile(
        id: 'rewards',
        label: s.rewardsMenu,
        subtitle: s.newHomeRewardsHint,
        icon: Icons.redeem_rounded,
        color: const Color(0xFFC23A72),
        open: _go(FluxerCollectionScreen.route),
      ),
    ];
  }

  /// Lo que solo tienen algunos: TV en directo, calendario, descargas…
  static List<FluxerHomeTile> extras(BuildContext context, {required bool liveTv}) {
    final l10n = AppLocalizations.of(context);
    final getIt = GetIt.instance;
    final sync = getIt.isRegistered<PluginSyncService>() ? getIt<PluginSyncService>() : null;
    const color = Color(0xFF22506B);
    return [
      if (liveTv && _prefs.get(UserPreferences.showLiveTvButton))
        FluxerHomeTile(id: 'livetv', label: l10n.liveTv, icon: Icons.live_tv_rounded, color: color, open: _go(Destinations.liveTvGuide)),
      if (_prefs.get(UserPreferences.syncPlayEnabled) && _prefs.get(UserPreferences.showSyncPlayButton))
        FluxerHomeTile(
          id: 'syncplay',
          label: l10n.watchParties,
          icon: Icons.groups_rounded,
          color: color,
          open: (context) => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => watchTogetherScreen()))),
        ),
      if (_prefs.get(UserPreferences.showSeerrButton) && (sync?.seerrEntryAvailable ?? false))
        FluxerHomeTile(
          id: 'seerr',
          label: getIt<SeerrPreferences>().labelOrDefault(l10n.seerr),
          icon: Icons.playlist_add_rounded,
          color: color,
          open: _go(Destinations.seerrDiscover),
        ),
      if (_prefs.get(UserPreferences.showCalendarButton) && (sync?.calendarAvailable ?? false))
        FluxerHomeTile(id: 'calendar', label: l10n.calendar, icon: Icons.calendar_month_rounded, color: color, open: _go(Destinations.calendar)),
      if (DownloadsNavSlot.isOffered() && DownloadsNavSlot.hasSavedMedia())
        FluxerHomeTile(
          id: 'downloads',
          label: l10n.savedMedia,
          icon: Icons.download_for_offline_outlined,
          color: color,
          open: showDownloadsDialog,
        ),
    ];
  }

  /// Los botones de colores: lo demás del menú.
  static List<FluxerHomeTile> tiles(BuildContext context, FluxerNewHomeModel model) => [
        libraries(context),
        ?platforms(context),
        ?sagas(context),
        ?universes(context),
        genres(context),
        ?topics(context),
        ?favorites(context),
        ...extras(context, liveTv: model.hasLiveTv),
        FluxerHomeTile(
          id: 'account',
          label: FluxerStrings.of(context).myAccount,
          icon: Icons.person_outline_rounded,
          color: const Color(0xFF2A3B5F),
          open: (context) => _panel(context, const FluxerAccountScreen()),
        ),
        gear(context),
        ?editMenu(context),
      ];

  /// Abre «Ordenar Inicio»; null si aún no han llegado las filas del Hub.
  static FluxerHomeTile? edit(BuildContext context) => !FluxerHomeArrange.available
      ? null
      : FluxerHomeTile(
          id: 'edit',
          label: FluxerStrings.of(context).editHome,
          icon: Icons.edit_outlined,
          color: const Color(0xFF3A3F4B),
          open: FluxerHomeArrange.openFrom,
        );

  /// El botón de abajo: ordenar Inicio o el tamaño de las tarjetas.
  static FluxerHomeTile? editMenu(BuildContext context) => switch (edit(context)) {
        null => null,
        final tile => FluxerHomeTile(
            id: tile.id,
            label: tile.label,
            icon: tile.icon,
            color: tile.color,
            open: (context) => unawaited(showFluxerHomeGear(context, showSettings: false)),
          ),
      };

  /// Lo del menú del perfil (fluxer_home_menu.dart): lo de la cuenta y el
  /// aparato. Lo que es para ver ya está en Inicio.
  static List<FluxerHomeTile> menu(BuildContext context) {
    final s = FluxerStrings.of(context);
    final l10n = AppLocalizations.of(context);
    final getIt = GetIt.instance;
    final messages = getIt.isRegistered<ServerMessagesService>() ? getIt<ServerMessagesService>() : null;
    return [
      if (FluxerGaming.enabled)
        FluxerHomeTile(id: 'avatars', label: s.myAvatars, icon: Icons.face_rounded, open: _go(FluxerAvatarsScreen.route)),
      if (!PlatformDetection.isTV && activeServerSupports((f) => f.supportsRemoteControl))
        FluxerHomeTile(id: 'remote', label: l10n.remoteControl, icon: Icons.settings_remote_outlined, open: showRemoteControlDialog),
      if (FriendsNavSlot.isOffered() && FriendsNavSlot.isAvailable())
        FluxerHomeTile(id: 'friends', label: l10n.friends, icon: Icons.people_alt_outlined, open: (context) => unawaited(FriendsNavSlot.open(context))),
      if (_prefs.get(UserPreferences.showServerMessagesButton) && (messages?.hasAnything ?? false))
        FluxerHomeTile(id: 'messages', label: l10n.serverMessages, icon: Icons.info_outline_rounded, open: (context) => unawaited(showServerMessagesDialog(context))),
      FluxerHomeTile(id: 'speed', label: s.speedTest, icon: Icons.speed_rounded, open: (context) => _panel(context, const FluxerSpeedTestScreen())),
      if (FluxerPerformance.offered)
        FluxerHomeTile(id: 'performance', label: s.performanceTest, icon: Icons.bolt_rounded, open: (context) => _panel(context, const FluxerPerformanceScreen())),
      FluxerHomeTile(id: 'refresh', label: s.newHomeRefresh, icon: Icons.refresh_rounded, open: _refresh),
      ...extras(context, liveTv: FluxerNewHomeModel.liveTv),
    ];
  }

  static bool _atHome(BuildContext context) => GoRouter.of(context).state.uri.path == Destinations.home;

  static void _refresh(BuildContext context) {
    if (_atHome(context)) return homeRefreshBus.request(newMediaBar: true);
    homeRefreshBus.requestAfterNavigation();
    context.go(Destinations.home);
  }

  /// El menú del avatar en un servidor que no es de Fluxer.
  static List<FluxerHomeTile> account(BuildContext context, FluxerNewHomeModel model) {
    final s = FluxerStrings.of(context);
    final l10n = AppLocalizations.of(context);
    final getIt = GetIt.instance;
    final messages = getIt.isRegistered<ServerMessagesService>() ? getIt<ServerMessagesService>() : null;
    return [
      FluxerHomeTile(
        id: 'subscription',
        label: s.mySubscription,
        icon: Icons.card_membership_rounded,
        open: (context) => _panel(context, const FluxerAccountScreen()),
      ),
      FluxerHomeTile(id: 'profiles', label: s.switchProfile, icon: Icons.switch_account_outlined, open: showUserMenu),
      if (FluxerGaming.enabled)
        FluxerHomeTile(id: 'avatars', label: s.myAvatars, icon: Icons.face_rounded, open: _go(FluxerAvatarsScreen.route)),
      if (FriendsNavSlot.isOffered() && FriendsNavSlot.isAvailable())
        FluxerHomeTile(
          id: 'friends',
          label: l10n.friends,
          icon: Icons.people_alt_outlined,
          open: (context) => unawaited(FriendsNavSlot.open(context)),
        ),
      if (_prefs.get(UserPreferences.showServerMessagesButton) && (messages?.hasAnything ?? false))
        FluxerHomeTile(
          id: 'messages',
          label: l10n.serverMessages,
          icon: Icons.info_outline_rounded,
          open: (context) => unawaited(showServerMessagesDialog(context)),
        ),
      ...extras(context, liveTv: model.hasLiveTv),
      FluxerHomeTile(
        id: 'speed',
        label: s.speedTest,
        icon: Icons.speed_rounded,
        open: (context) => _panel(context, const FluxerSpeedTestScreen()),
      ),
      if (FluxerPerformance.offered)
        FluxerHomeTile(id: 'performance', label: s.performanceTest, icon: Icons.bolt_rounded, open: (context) => _panel(context, const FluxerPerformanceScreen())),
      FluxerHomeTile(
        id: 'refresh',
        label: s.newHomeRefresh,
        icon: Icons.refresh_rounded,
        open: (_) => homeRefreshBus.request(newMediaBar: true),
      ),
      settings(context),
      ?edit(context),
    ];
  }

  static List<FluxerHomeTile> genreList(BuildContext context, FluxerNewHomeModel model) => [
        for (final (i, genre) in model.genres.take(24).indexed)
          FluxerHomeTile(
            id: genre.key,
            label: genre.name,
            icon: _genreIcon(genre.name),
            color: _genreColors[i % _genreColors.length],
            open: (context) => context.push(genre.route()),
          ),
        FluxerHomeTile(
          id: 'all',
          label: FluxerStrings.of(context).newHomeAllGenres,
          icon: Icons.grid_view_rounded,
          color: const Color(0xFF3A3F4B),
          open: _go(Destinations.allGenres),
        ),
      ];

  static List<FluxerHomeTile> topicList(BuildContext context, FluxerNewHomeModel model) => [
        for (final (i, topic) in model.topics.indexed)
          FluxerHomeTile(
            id: '${topic.id}',
            label: topic.name,
            subtitle: topic.subtopics.map((sub) => sub.name).where((name) => name.isNotEmpty).take(4).join(' · '),
            image: topic.cardImage,
            icon: topic.cardImage == null ? topic.subtopics.first.iconData : null,
            color: _genreColors[i % _genreColors.length],
            open: _go('${FluxerTopicsScreen.route}?topic=${topic.id}'),
          ),
      ];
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

/// Uno de los botones: se pulsa con el dedo o el ratón; con el mando, desde la fila.
class FluxerHomeTileView extends StatefulWidget {
  const FluxerHomeTileView({
    super.key,
    required this.kind,
    required this.tile,
    required this.width,
    required this.height,
    required this.focused,
    required this.focusColor,
  });

  final FluxerTileKind kind;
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
    final radius = BorderRadius.circular((_h * 0.13).clamp(10, 20));
    final lit = widget.focused || _hovered;
    return Semantics(
      button: true,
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
            scale: lit ? 1.03 : 1,
            duration: const Duration(milliseconds: 140),
            child: Stack(children: [Container(
              width: widget.width,
              height: _h,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: _tile.color, borderRadius: radius),
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                color: _hovered && !widget.focused ? Colors.white.withValues(alpha: 0.08) : null,
              ),
              // El tamaño de texto del aparato ya está en el alto.
              child: MediaQuery.withNoTextScaling(
                child: switch (widget.kind) {
                  FluxerTileKind.button => _button(),
                  FluxerTileKind.card => _card(),
                  FluxerTileKind.me => FluxerHomeMe(height: _h),
                  FluxerTileKind.genre => _genre(),
                  FluxerTileKind.topic => _topic(),
                },
              ),
            ),
              if (widget.focused)
                Positioned.fill(
                  child: IgnorePointer(
                    child: FluxerGlideRing(
                      decoration: BoxDecoration(borderRadius: radius, border: Border.all(color: widget.focusColor, width: 3)),
                    ),
                  ),
                ),
            ]),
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

  Widget _card() {
    // Las dos de media pantalla del móvil: todo más junto.
    final tight = widget.width < _h * 2.4;
    return Padding(
        padding: EdgeInsets.symmetric(horizontal: _h * (tight ? 0.13 : 0.2)),
        child: Row(
          spacing: _h * (tight ? 0.11 : 0.17),
          children: [
            _icon(_h * (tight ? 0.36 : 0.46)),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: _text(_tile.label, _h * (tight ? 0.18 : 0.2))),
                  if (_tile.subtitle case final subtitle?) _text(subtitle, _h * (tight ? 0.135 : 0.145), weight: FontWeight.w500, maxLines: tight || _tile.progress == null ? 2 : 1),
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
  }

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
              maxWidth: 960,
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _text(_tile.label, _h * 0.12, color: Colors.white),
                if (_tile.subtitle case final subtitle?) _text(subtitle, _h * 0.073, weight: FontWeight.w500, color: Colors.white),
              ],
            ),
          ),
        ],
      );
}
