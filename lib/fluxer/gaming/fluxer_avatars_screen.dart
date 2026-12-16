// FluxerPlayer: «Mis avatares» del modo Gaming. En pantallas anchas, la rejilla
// y al lado el elegido; en el móvil, el elegido se abre desde abajo.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/navigation_layout.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../app_login/fluxer_profile_panel.dart' show fluxerSheetColor;
import '../fluxer_strings.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_rewards.dart';
import 'fluxer_rewards_loader.dart';
import 'quiz/fluxer_quiz_widgets.dart' show QuizChoice;

enum _Show { all, owned, pending, secret }

const _secretColors = [Color(0xFF8B5CF6), Color(0xFF4C1D95)];

class FluxerAvatarsScreen extends StatefulWidget {
  const FluxerAvatarsScreen({super.key});

  static const route = '/fluxer/achievements/avatars';

  @override
  State<FluxerAvatarsScreen> createState() => _FluxerAvatarsScreenState();
}

class _FluxerAvatarsScreenState extends State<FluxerAvatarsScreen> with FluxerRewardsLoader {
  final _wearFocus = FocusNode(debugLabel: 'FluxerAvatarWear');

  _Show _show = _Show.all;
  int? _selected;

  /// El avatar desde el que se fue al botón, para volver a él.
  FocusNode? _cameFrom;

  @override
  void dispose() {
    _wearFocus.dispose();
    super.dispose();
  }

  bool _matches(FluxerRewardAvatar a) => switch (_show) {
        _Show.all => true,
        _Show.owned => a.owned,
        _Show.pending => !a.owned && !a.secret,
        _Show.secret => a.secret,
      };

  Future<void> _wear(FluxerRewardAvatar avatar) {
    final worn = rewards?.equipped.avatarId == avatar.id;
    return equipReward({'avatar_id': worn ? null : avatar.id}, picture: true);
  }

  Future<void> _openSheet(FluxerRewardAvatar avatar, String pack) async {
    final worn = rewards?.equipped.avatarId == avatar.id;
    final wear = await showFocusRestoringModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: fluxerSheetColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AvatarInfo(avatar, pack: pack, size: 150),
            if (avatar.owned) ...[
              const SizedBox(height: 20),
              _WearButton(worn: worn, onPressed: () => Navigator.pop(context, true)),
            ],
          ],
        ),
      ),
    );
    if (wear == true && mounted) await _wear(avatar);
  }

  @override
  Widget build(BuildContext context) {
    final data = rewards;
    final s = FluxerStrings.of(context);
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: NavigationLayout(
        activeRoute: FluxerAvatarsScreen.route,
        showBackButton: PlatformDetection.useMobileUi,
        child: data == null
            ? rewardsWaiting(s)
            : SafeArea(
                child: LayoutBuilder(
                  builder: (context, size) => _content(data, s, wide: size.maxWidth >= 760 && size.maxHeight >= 420, width: size.maxWidth),
                ),
              ),
      ),
    );
  }

  Widget _content(FluxerRewardsData data, FluxerStrings s, {required bool wide, required double width}) {
    final phone = PlatformDetection.useMobileUi;
    // Hueco de la barra lateral cerrada.
    final left = phone ? 16.0 : 104.0;
    final right = phone ? 16.0 : 40.0;
    final all = [for (final p in data.packs) ...p.avatars];
    if (_show == _Show.secret && !all.any((a) => a.secret)) _show = _Show.all;
    final sections = [
      for (final p in data.packs) (name: p.name, description: p.description, avatars: [...p.avatars.where(_matches)]),
    ]..removeWhere((p) => p.avatars.isEmpty);

    final shown = [for (final p in sections) ...p.avatars.map((a) => (avatar: a, pack: p.name))];
    final wanted = _selected ?? data.equipped.avatarId;
    final selected = shown.where((e) => e.avatar.id == wanted).firstOrNull ?? shown.firstOrNull;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(left, phone ? 72 : 32, right, 4),
      child: _header(data, s, all),
    );
    final panelWidth = (width * 0.28).clamp(230.0, 360.0);
    final gridWidth = width - left - (wide ? panelWidth + right + 24 : right);
    final columns = wide ? (gridWidth / 130).floor().clamp(5, 8) : (gridWidth / 105).floor().clamp(3, 8);

    final grid = CustomScrollView(
      // Con el mando hay que tener hecha la fila a la que se baja.
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      slivers: [
        if (!wide) SliverToBoxAdapter(child: header),
        if (sections.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(left, 32, 0, 0),
            sliver: SliverToBoxAdapter(child: Text(s.avatarsNone, style: _text(15, alpha: 0.7))),
          ),
        for (final (section, pack) in sections.indexed) ...[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(left, section == 0 ? 12 : 22, wide ? 8 : right, 10),
            sliver: SliverToBoxAdapter(child: _PackTitle(pack.name, pack.description)),
          ),
          SliverPadding(
            padding: EdgeInsets.only(left: left, right: wide ? 8 : right),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: wide ? 1 : 0.79,
              ),
              itemCount: pack.avatars.length,
              itemBuilder: (context, i) {
                final avatar = pack.avatars[i];
                final worn = data.equipped.avatarId == avatar.id;
                return _AvatarTile(
                  key: ValueKey('avatar-${avatar.id}'),
                  avatar,
                  worn: worn,
                  selected: wide && selected?.avatar.id == avatar.id,
                  label: !wide,
                  autofocus: PlatformDetection.isTV && section == 0 && i == 0,
                  onFocus: () => setState(() => _selected = avatar.id),
                  // Con el mando, OK se lo pone; si ya lo lleva, va al botón.
                  onActivate: () {
                    if (!wide) {
                      unawaited(_openSheet(avatar, pack.name));
                    } else if (worn) {
                      _toButton();
                    } else if (avatar.owned) {
                      unawaited(_wear(avatar));
                    }
                  },
                  onTap: () => wide ? setState(() => _selected = avatar.id) : unawaited(_openSheet(avatar, pack.name)),
                  onRight: wide && (i % columns == columns - 1 || i == pack.avatars.length - 1) ? _toButton : null,
                );
              },
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 40)),
      ],
    );
    if (!wide) return grid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: grid),
              const SizedBox(width: 16),
              Padding(
                padding: EdgeInsets.fromLTRB(0, 12, right, 28),
                child: SizedBox(width: panelWidth, child: selected == null ? null : _panel(data, selected.avatar, selected.pack)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _toButton() {
    final from = FocusManager.instance.primaryFocus;
    if (_wearFocus.context == null) return;
    _cameFrom = from;
    _wearFocus.requestFocus();
  }

  Widget _header(FluxerRewardsData data, FluxerStrings s, List<FluxerRewardAvatar> all) {
    final owned = all.where((a) => a.owned).length;
    final part = all.isEmpty ? 0.0 : owned / all.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.myAvatars, style: _text(PlatformDetection.useMobileUi ? 24 : 28, weight: FontWeight.w800)),
        const SizedBox(height: 6),
        if (data.syncing)
          Text(s.rewardsSyncing, style: _text(14, alpha: 0.7))
        else
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(s.rewardsCount(owned, all.length), style: _text(14, alpha: 0.75)),
              SizedBox(
                width: 160,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: part,
                    minHeight: 6,
                    color: AppColorScheme.accent,
                    backgroundColor: AppColorScheme.onBackground.withValues(alpha: 0.15),
                  ),
                ),
              ),
              Text('${(part * 100).floor()} %', style: _text(14, weight: FontWeight.w700)),
            ],
          ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              for (final (show, label) in [
                (_Show.all, s.avatarsAll),
                (_Show.owned, s.avatarsOwned),
                (_Show.pending, s.avatarsPending),
                if (all.any((a) => a.secret)) (_Show.secret, s.avatarsSecret),
              ])
                QuizChoice(label: label, selected: _show == show, onPressed: () => setState(() => _show = show)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _panel(FluxerRewardsData data, FluxerRewardAvatar avatar, String pack) {
    final tint = avatar.secret ? _secretColors.first : AppColorScheme.accent;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: AppRadius.circular(20),
        border: Border.all(color: AppColorScheme.onSurface.withValues(alpha: 0.14)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.alphaBlend(tint.withValues(alpha: 0.28), AppColorScheme.surface), AppColorScheme.surface],
          stops: const [0, 0.7],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, size) => Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: _AvatarInfo(avatar, pack: pack, size: math.min(size.maxWidth * 0.8, size.maxHeight * 0.4)),
              ),
            ),
            if (avatar.owned) ...[
              const SizedBox(height: 12),
              Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: (_, event) {
                  if (!event.isActionable || !event.logicalKey.isLeftKey) return KeyEventResult.ignored;
                  final from = _cameFrom;
                  if (from?.context == null) return KeyEventResult.ignored;
                  from!.requestFocus();
                  return KeyEventResult.handled;
                },
                child: _WearButton(
                  focusNode: _wearFocus,
                  worn: data.equipped.avatarId == avatar.id,
                  onPressed: () => unawaited(_wear(avatar)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

TextStyle _text(double size, {FontWeight weight = FontWeight.w400, double alpha = 1}) => TextStyle(
      color: AppColorScheme.onBackground.withValues(alpha: alpha),
      fontSize: size,
      fontWeight: weight,
    );

class _WearButton extends StatelessWidget {
  const _WearButton({required this.worn, required this.onPressed, this.focusNode});

  final bool worn;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return FluxerWizardButton(
      focusNode: focusNode,
      label: worn ? s.avatarTakeOff : s.avatarWear,
      filled: !worn,
      onPressed: onPressed,
    );
  }
}

/// El nombre del pack con su línea.
class _PackTitle extends StatelessWidget {
  const _PackTitle(this.name, this.description);

  final String name;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final description = this.description;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, size) => Row(
            spacing: 12,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: size.maxWidth * 0.8),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: _text(17, weight: FontWeight.w700)),
              ),
              Expanded(child: Divider(height: 1, color: AppColorScheme.onBackground.withValues(alpha: 0.18))),
            ],
          ),
        ),
        if (description != null && description.isNotEmpty) Text(description, style: _text(13, alpha: 0.7)),
      ],
    );
  }
}

/// Lo que se cuenta de un avatar, al lado de la rejilla o desde abajo.
class _AvatarInfo extends StatelessWidget {
  const _AvatarInfo(this.avatar, {required this.pack, required this.size});

  final FluxerRewardAvatar avatar;
  final String pack;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final earnedAt = avatar.earnedAt;
    final how = switch (avatar) {
      _ when avatar.secret => s.secretAchievementHint,
      _ when !avatar.owned => avatar.how ?? s.rewardNotByWatching,
      _ when avatar.source == 'gift' => s.avatarFromGift,
      _ when avatar.source == 'admin' => s.avatarFromFluxer,
      _ => avatar.how,
    };
    return Column(
      children: [
        _AvatarImage(avatar, size: size),
        const SizedBox(height: 12),
        Text(
          avatar.secret ? s.avatarSecret : avatar.name,
          textAlign: TextAlign.center,
          style: _text(20, weight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(s.avatarPack(pack), textAlign: TextAlign.center, style: _text(13, alpha: 0.7)),
        if (how != null) ...[
          const SizedBox(height: 12),
          if (!avatar.secret)
            Text(
              avatar.owned ? s.avatarHowEarned : s.avatarHowToEarn,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColorScheme.accent, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          const SizedBox(height: 2),
          Text(how, textAlign: TextAlign.center, style: _text(14, alpha: 0.9)),
        ],
        if (avatar.owned && earnedAt != null) ...[
          const SizedBox(height: 6),
          Text(
            s.avatarEarnedOn(MaterialLocalizations.of(context).formatShortDate(earnedAt)),
            textAlign: TextAlign.center,
            style: _text(12, alpha: 0.65),
          ),
        ],
        if (!avatar.owned && avatar.progress != null) ...[
          const SizedBox(height: 14),
          FluxerRewardProgress(avatar),
        ],
      ],
    );
  }
}

class _AvatarTile extends StatefulWidget {
  const _AvatarTile(
    this.avatar, {
    super.key,
    required this.worn,
    required this.selected,
    required this.label,
    required this.autofocus,
    required this.onFocus,
    required this.onActivate,
    required this.onTap,
    required this.onRight,
  });

  final FluxerRewardAvatar avatar;
  final bool worn, selected, autofocus;

  /// Con el nombre debajo.
  final bool label;
  final VoidCallback onFocus, onActivate, onTap;

  /// A la derecha del último de la fila.
  final VoidCallback? onRight;

  @override
  State<_AvatarTile> createState() => _AvatarTileState();
}

class _AvatarTileState extends State<_AvatarTile> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (isActivateKey(event)) {
      widget.onActivate();
      return KeyEventResult.handled;
    }
    final onRight = widget.onRight;
    if (onRight != null && event.isActionable && event.logicalKey.isRightKey) {
      onRight();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final avatar = widget.avatar;
    final s = FluxerStrings.of(context);
    final name = avatar.secret ? s.avatarSecret : avatar.name;
    final accent = AppColorScheme.accent;
    final circle = AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, size) {
          final badge = math.max(20.0, size.maxWidth * 0.26);
          return Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 3,
                    color: _focused
                        ? accent
                        : widget.selected
                            ? accent.withValues(alpha: 0.55)
                            : Colors.transparent,
                  ),
                  boxShadow: [if (_focused) BoxShadow(color: accent.withValues(alpha: 0.55), blurRadius: 16, spreadRadius: 1)],
                ),
                child: _AvatarImage(avatar),
              ),
              if (widget.worn)
                Positioned(right: 0, bottom: 0, child: _Mark(Icons.check_rounded, size: badge, color: accent, iconColor: AppColorScheme.onAccent))
              else if (!avatar.owned && !avatar.secret)
                Positioned(right: 0, bottom: 0, child: _Mark(Icons.lock_rounded, size: badge, color: AppColorScheme.surfaceVariant, iconColor: AppColorScheme.onSurface)),
              if (avatar.isNew)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(10)),
                    child: Text(s.rewardNew, style: TextStyle(color: AppColorScheme.onAccent, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          );
        },
      ),
    );
    return Focus(
      autofocus: widget.autofocus,
      onKeyEvent: _onKey,
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (!focused) return;
        widget.onFocus();
        unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200)));
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Semantics(
            button: true,
            selected: widget.worn,
            label: widget.label ? null : name,
            child: !widget.label
                ? circle
                : Column(
                    children: [
                      circle,
                      const SizedBox(height: 4),
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: _text(12, weight: FontWeight.w600, alpha: avatar.owned ? 1 : 0.65).copyWith(height: 1.15),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon, {required this.size, required this.color, required this.iconColor});

  final IconData icon;
  final double size;
  final Color color, iconColor;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(color: AppColorScheme.background, width: 2),
        ),
        child: Icon(icon, size: size * 0.55, color: iconColor),
      );
}

/// El avatar en círculo: en gris sin conseguir, y con «?» si es secreto.
class _AvatarImage extends StatelessWidget {
  const _AvatarImage(this.avatar, {this.size});

  final FluxerRewardAvatar avatar;

  /// Null: lo que haya.
  final double? size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: ClipOval(
          child: LayoutBuilder(
            builder: (context, box) {
              if (avatar.secret) {
                return DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: _secretColors),
                  ),
                  child: Center(child: Icon(Icons.question_mark_rounded, color: Colors.white, size: box.maxWidth * 0.5)),
                );
              }
              final placeholder = ColoredBox(
                color: AppColorScheme.surfaceVariant,
                child: Center(child: Icon(Icons.person, size: box.maxWidth * 0.5, color: Colors.white54)),
              );
              return fluxerFaded(
                avatar,
                avatar.imageUrl.isEmpty
                    ? placeholder
                    : OfflineAwareImage(imageUrl: avatar.imageUrl, fit: BoxFit.cover, errorWidget: (_, _, _) => placeholder),
              );
            },
          ),
        ),
      );
}
