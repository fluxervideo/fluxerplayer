// FluxerPlayer: «Logros» y «Avatares» del modo Gaming.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../../auth/repositories/session_repository.dart';
import '../../auth/repositories/user_repository.dart';
import '../../auth/store/authentication_store.dart';
import '../../data/services/profile_picture_service.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_client.dart';
import '../server_message/fluxer_server_message.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_achievement_image.dart';
import 'fluxer_rewards.dart';

class FluxerRewardsScreen extends StatefulWidget {
  const FluxerRewardsScreen({super.key, this.avatars = false});

  static const route = '/fluxer/achievements';
  static const avatarsRoute = '/fluxer/achievements/avatars';

  final bool avatars;

  @override
  State<FluxerRewardsScreen> createState() => _FluxerRewardsScreenState();
}

class _FluxerRewardsScreenState extends State<FluxerRewardsScreen> {
  /// Mientras el Hub lee por primera vez lo que ha visto, se vuelve a pedir.
  static const _retryEvery = Duration(seconds: 5);
  static const _maxRetries = 12;

  FluxerRewardsData? _data;
  bool _failed = false;
  bool _busy = false;
  int _retries = 0;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final data = await FluxerRewards.load();
    if (!mounted) return;
    setState(() {
      _failed = data == null && _data == null;
      _data = data ?? _data;
    });
    if (data == null) return;
    if (data.syncing && _retries++ < _maxRetries) {
      _retry = Timer(_retryEvery, () => unawaited(_load()));
    } else if (data.achievements.any((a) => a.isNew) || data.packs.any((p) => p.avatars.any((a) => a.isNew))) {
      unawaited(FluxerRewards.markSeen());
    }
  }

  Future<void> _equip(Map<String, dynamic> body, {bool picture = false}) async {
    if (_busy) return;
    final s = FluxerStrings.of(context);
    setState(() => _busy = true);
    try {
      if (await FluxerRewards.equip(body)) {
        if (picture) await _refreshPicture();
        await _load();
      } else {
        showFluxerServerMessage(text: s.hubUnreachable);
      }
    } on FluxerHubMessage catch (e) {
      showFluxerServerMessage(text: e.message ?? s.hubUnreachable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// La foto del menú: el Hub la cambia en el servidor, y aquí se vuelve a leer.
  Future<void> _refreshPicture() async {
    final session = GetIt.instance<SessionRepository>();
    final serverId = session.activeServerId;
    final userId = session.activeUserId;
    if (serverId == null || userId == null) return;
    final service = ProfilePictureService(
      GetIt.instance<MediaServerClient>(),
      GetIt.instance<AuthenticationStore>(),
      GetIt.instance<UserRepository>(),
      serverId: serverId,
      userId: userId,
    );
    // Tarda unos segundos en llegar al servidor.
    unawaited(Future<void>.delayed(const Duration(seconds: 4), service.refreshImageTag));
  }

  Future<void> _openAvatar(FluxerRewardAvatar avatar) async {
    final s = FluxerStrings.of(context);
    final worn = _data?.equipped.avatarId == avatar.id;
    final wear = await _showReward(
      image: _Avatar(avatar, size: 160),
      title: avatar.name,
      text: avatar.owned ? null : avatar.how ?? s.rewardNotByWatching,
      state: avatar,
      actions: [if (avatar.owned) (worn ? s.avatarTakeOff : s.avatarWear, 'wear')],
    );
    if (wear == 'wear') await _equip({'avatar_id': worn ? null : avatar.id}, picture: true);
  }

  Future<void> _openAchievement(FluxerAchievement a) async {
    final s = FluxerStrings.of(context);
    final equipped = _data!.equipped;
    final wearsTitle = equipped.titleId == a.id;
    final badges = [for (final b in equipped.badges) b.id];
    final shown = badges.contains(a.id);
    var show = shown;
    final action = await _showReward(
      image: _Badge(a, frame: _data!.frames[a.rarity], size: 160),
      title: a.name ?? s.secretAchievement,
      text: a.secret ? s.secretAchievementHint : a.description,
      state: a,
      actions: [
        if (a.owned && a.title != null) (wearsTitle ? s.titleTakeOff : s.titleWear(a.title!), 'title'),
      ],
      check: a.owned && (shown || badges.length < FluxerEquipped.maxBadges) ? (s.badgeShow, shown, (v) => show = v) : null,
    );
    if (action == 'title') await _equip({'achievement_id': wearsTitle ? null : a.id});
    // Se guarda al cerrar.
    if (show != shown) await _equip({'badges': shown ? (badges..remove(a.id)) : [...badges, a.id]});
  }

  Future<String?> _showReward({
    required Widget image,
    required String title,
    required String? text,
    required FluxerRewardState state,
    required List<(String, String)> actions,
    (String, bool, ValueChanged<bool>)? check,
  }) {
    final s = FluxerStrings.of(context);
    return showFocusRestoringDialog<String>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: AppColorScheme.surface,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                image,
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColorScheme.onSurface, fontSize: 20, fontWeight: FontWeight.w700),
                ),
                if (text != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.75), fontSize: 14),
                  ),
                ],
                if (!state.owned && state.progress != null) ...[
                  const SizedBox(height: 16),
                  _Progress(state),
                ],
                if (check case (final label, final value, final onChanged)) ...[
                  const SizedBox(height: 16),
                  _Check(label: label, value: value, onChanged: onChanged),
                ],
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final (i, (label, value)) in actions.indexed)
                      FluxerWizardButton(label: label, filled: i == 0, autofocus: i == 0, onPressed: () => Navigator.pop(context, value)),
                    FluxerWizardButton(label: s.close, autofocus: actions.isEmpty, onPressed: () => Navigator.pop(context)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final s = FluxerStrings.of(context);
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: NavigationLayout(
        activeRoute: widget.avatars ? FluxerRewardsScreen.avatarsRoute : FluxerRewardsScreen.route,
        showBackButton: PlatformDetection.useMobileUi,
        child: data == null
            ? Center(
                child: _failed
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 16,
                        children: [
                          Text(s.rewardsFailed, textAlign: TextAlign.center, style: TextStyle(color: AppColorScheme.onBackground)),
                          FluxerWizardButton(
                            label: s.retry,
                            filled: true,
                            autofocus: true,
                            onPressed: () {
                              setState(() => _failed = false);
                              unawaited(_load());
                            },
                          ),
                        ],
                      )
                    : const CircularProgressIndicator(),
              )
            : _content(data, s),
      ),
    );
  }

  Widget _content(FluxerRewardsData data, FluxerStrings s) {
    final phone = PlatformDetection.useMobileUi;
    // Hueco de la barra lateral cerrada.
    final left = phone ? 16.0 : 104.0;
    final right = phone ? 16.0 : 48.0;
    final all = widget.avatars
        ? <FluxerRewardState>[for (final p in data.packs) ...p.avatars]
        : <FluxerRewardState>[...data.achievements];
    final sections = widget.avatars
        ? [for (final p in data.packs) (p.name, p.description, <FluxerRewardState>[...p.avatars])]
        : [
            for (final g in data.groups)
              (g.name, null, <FluxerRewardState>[...data.achievements.where((a) => a.groupId == g.id)]),
            (s.others, null, <FluxerRewardState>[...data.achievements.where((a) => !data.groups.any((g) => g.id == a.groupId))]),
          ];
    var first = true;
    return SafeArea(
      child: CustomScrollView(
        // Con el mando hay que tener hecha la fila a la que se baja.
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(left, phone ? 72 : 40, right, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.avatars ? s.avatars : s.achievements,
                    style: TextStyle(color: AppColorScheme.onBackground, fontSize: phone ? 24 : 30, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    data.syncing ? s.rewardsSyncing : s.rewardsCount(all.where((r) => r.owned).length, all.length),
                    style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
          for (final (name, description, items) in sections)
            if (items.isNotEmpty) ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(left, 20, right, 12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: TextStyle(color: AppColorScheme.onBackground, fontSize: 18, fontWeight: FontWeight.w700)),
                      if (description != null && description.isNotEmpty)
                        Text(description, style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 13)),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.only(left: left, right: right),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: phone ? 130 : 170,
                    mainAxisExtent: phone ? 176 : 208,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final item = items[i];
                    final autofocus = first && i == 0;
                    if (i == 0) first = false;
                    final size = phone ? 84.0 : 110.0;
                    return switch (item) {
                      FluxerRewardAvatar() => _RewardTile(
                          key: ValueKey('avatar-${item.id}'),
                          image: _Avatar(item, size: size),
                          label: item.name,
                          state: item,
                          note: data.equipped.avatarId == item.id ? s.wearing : null,
                          autofocus: autofocus,
                          onTap: () => unawaited(_openAvatar(item)),
                        ),
                      FluxerAchievement() => _RewardTile(
                          key: ValueKey('achievement-${item.id}'),
                          image: _Badge(item, frame: data.frames[item.rarity], size: size),
                          label: item.name ?? s.secretAchievement,
                          state: item,
                          note: data.equipped.titleId == item.id ? s.wearing : null,
                          autofocus: autofocus,
                          onTap: () => unawaited(_openAchievement(item)),
                        ),
                      _ => const SizedBox.shrink(),
                    };
                  },
                ),
              ),
            ],
          const SliverToBoxAdapter(child: SizedBox(height: 48)),
        ],
      ),
    );
  }
}

class _RewardTile extends StatefulWidget {
  const _RewardTile({
    super.key,
    required this.image,
    required this.label,
    required this.state,
    required this.note,
    required this.autofocus,
    required this.onTap,
  });

  final Widget image;
  final String label;
  final FluxerRewardState state;
  final String? note;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  State<_RewardTile> createState() => _RewardTileState();
}

class _RewardTileState extends State<_RewardTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final note = widget.note ?? (state.isNew ? FluxerStrings.of(context).rewardNew : null);
    return InkWell(
      autofocus: widget.autofocus && PlatformDetection.isTV,
      borderRadius: BorderRadius.circular(14),
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f) unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200)));
      },
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
        decoration: BoxDecoration(
          color: _focused ? AppColorScheme.onSurface.withValues(alpha: 0.1) : null,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _focused ? AppColorScheme.accent : Colors.transparent, width: 2),
        ),
        child: Column(
          children: [
            widget.image,
            const SizedBox(height: 8),
            Text(
              widget.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColorScheme.onBackground.withValues(alpha: state.owned ? 1 : 0.65),
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
            const Spacer(),
            if (note != null)
              Text(note, style: TextStyle(color: AppColorScheme.accent, fontSize: 11, fontWeight: FontWeight.w700))
            else if (!state.owned && state.progress != null)
              _Progress(state, compact: true),
          ],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.state, {this.compact = false});

  final FluxerRewardState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: state.progress,
        minHeight: compact ? 4 : 8,
        color: AppColorScheme.accent,
        backgroundColor: AppColorScheme.onSurface.withValues(alpha: 0.15),
      ),
    );
    if (compact) return bar;
    return Column(
      children: [
        bar,
        const SizedBox(height: 6),
        Text('${state.current ?? 0} / ${state.target}', style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.75), fontSize: 13)),
      ],
    );
  }
}

/// A gris sin tocar lo transparente.
const _grey = ColorFilter.matrix([
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// Sin conseguir, en gris.
Widget _faded(FluxerRewardState state, Widget child) => state.owned
    ? child
    : Opacity(
        opacity: 0.45,
        child: ColorFiltered(colorFilter: _grey, child: child),
      );

class _Avatar extends StatelessWidget {
  const _Avatar(this.avatar, {required this.size});

  final FluxerRewardAvatar avatar;
  final double size;

  Widget get _placeholder =>
      ColoredBox(color: AppColorScheme.surfaceVariant, child: Icon(Icons.person, size: size * 0.5, color: Colors.white54));

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipOval(
              child: _faded(
                avatar,
                avatar.imageUrl.isEmpty
                    ? _placeholder
                    : OfflineAwareImage(imageUrl: avatar.imageUrl, fit: BoxFit.cover, errorWidget: (_, _, _) => _placeholder),
              ),
            ),
            if (!avatar.owned) const Center(child: Icon(Icons.lock_rounded, color: Colors.white, size: 28, shadows: [Shadow(blurRadius: 8)])),
          ],
        ),
      );
}

Color fluxerRarityColor(String? rarity) => switch (rarity) {
      'bronze' => const Color(0xFFB8733A),
      'silver' => const Color(0xFFC0C5CE),
      'gold' => const Color(0xFFF2B632),
      'platinum' => const Color(0xFF8FD3F4),
      'diamond' => const Color(0xFF5B8CFF),
      _ => const Color(0xFF7A7F8C),
    };

/// La imagen del logro con el marco de su rareza encima; sin imagen, un trofeo.
/// Una opción que se marca y se desmarca sin cerrar la ventana.
class _Check extends StatefulWidget {
  const _Check({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_Check> createState() => _CheckState();
}

class _CheckState extends State<_Check> {
  late bool _value = widget.value;
  bool _focused = false;

  void _toggle() {
    setState(() => _value = !_value);
    widget.onChanged(_value);
  }

  @override
  Widget build(BuildContext context) => Focus(
        onFocusChange: (v) => setState(() => _focused = v),
        onKeyEvent: (_, event) {
          if (!isActivateKey(event)) return KeyEventResult.ignored;
          _toggle();
          return KeyEventResult.handled;
        },
        child: Semantics(
          checked: _value,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: AppRadius.circular(8),
                border: Border.all(color: _focused ? AppColorScheme.onSurface : Colors.transparent, width: 2),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  Icon(
                    _value ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                    color: _value ? AppColorScheme.accent : AppColorScheme.onSurface,
                  ),
                  Flexible(child: Text(widget.label, style: TextStyle(color: AppColorScheme.onSurface, fontSize: 15))),
                ],
              ),
            ),
          ),
        ),
      );
}

class _Badge extends StatelessWidget {
  const _Badge(this.achievement, {required this.frame, required this.size});

  final FluxerAchievement achievement;
  final String? frame;
  final double size;

  @override
  Widget build(BuildContext context) {
    final image = achievement.imageUrl;
    final trophy = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fluxerRarityColor(achievement.rarity).withValues(alpha: 0.18),
        border: Border.all(color: fluxerRarityColor(achievement.rarity), width: 3),
      ),
      child: Center(
        child: Icon(
          achievement.secret ? Icons.question_mark_rounded : Icons.emoji_events_rounded,
          color: fluxerRarityColor(achievement.rarity),
          size: size * 0.45,
        ),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: _faded(
        achievement,
        Stack(
          fit: StackFit.expand,
          children: [
            if (image == null) trophy else FluxerAchievementImage(image, fallback: trophy),
            if (image != null && frame != null) OfflineAwareImage(imageUrl: frame!, fit: BoxFit.contain, errorWidget: (_, _, _) => const SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}
