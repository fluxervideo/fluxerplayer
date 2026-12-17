// FluxerPlayer: «Logros» del modo Gaming.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:material_symbols_icons/symbols.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/offline_aware_image.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_achievement_image.dart';
import 'fluxer_gaming_page.dart';
import 'fluxer_rewards.dart';
import 'fluxer_rewards_loader.dart';

class FluxerRewardsScreen extends StatefulWidget {
  const FluxerRewardsScreen({super.key});

  static const route = '/fluxer/achievements';

  @override
  State<FluxerRewardsScreen> createState() => _FluxerRewardsScreenState();
}

class _FluxerRewardsScreenState extends State<FluxerRewardsScreen> with FluxerRewardsLoader {
  Future<void> _openAchievement(FluxerAchievement a) async {
    final s = FluxerStrings.of(context);
    final equipped = rewards!.equipped;
    final wearsTitle = equipped.titleId == a.id;
    final shown = equipped.badge?.id == a.id;
    var show = shown;
    final action = await _showReward(
      image: _Badge(a, frame: rewards!.frames[a.rarity], size: 160),
      title: a.name ?? s.secretAchievement,
      text: a.secret ? s.secretAchievementHint : a.description,
      state: a,
      wearable: a.title,
      actions: [if (a.owned && a.title != null) (wearsTitle ? s.titleTakeOff : s.titleWear(a.title!), 'title')],
      check: a.owned ? (s.badgeShow, shown, (v) => show = v) : null,
    );
    if (action == 'title') await equipReward({'achievement_id': wearsTitle ? null : a.id});
    // Se guarda al cerrar. Solo se lleva una: la nueva sustituye a la otra.
    if (show != shown) {
      await equipReward({'badges': [if (show) a.id]});
    }
  }

  Future<String?> _showReward({
    required Widget image,
    required String title,
    required String? text,
    required FluxerRewardState state,
    required String? wearable,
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
                if (wearable != null) ...[const SizedBox(height: 12), _TitleTag(wearable, fontSize: 14, maxLines: 2)],
                if (!state.owned && state.progress != null) ...[const SizedBox(height: 16), FluxerRewardProgress(state)],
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
    final data = rewards;
    final s = FluxerStrings.of(context);
    final all = data?.achievements ?? const [];
    final owned = all.where((a) => a.owned).length;
    return FluxerGamingPage(
      title: s.achievements,
      ready: data != null || rewardsFailed,
      trailing: data == null
          ? null
          : (size) => FluxerGamingCount(
              label: data.syncing ? s.rewardsSyncing : s.rewardsCount(owned, all.length),
              part: data.syncing || all.isEmpty ? null : owned / all.length,
              scale: size.s,
            ),
      builder: (context, size) => data == null ? rewardsWaiting(s) : _content(data, s, size),
    );
  }

  Widget _content(FluxerRewardsData data, FluxerStrings s, FluxerPageSize page) {
    final (:side, :wide, s: k, width: _, height: _) = page;
    final all = data.achievements;
    final sections = [
      for (final g in data.groups) (g.name, [...all.where((a) => a.groupId == g.id)]),
      (s.others, [...all.where((a) => !data.groups.any((g) => g.id == a.groupId))]),
    ];
    var first = true;
    return CustomScrollView(
      // Con el mando hay que tener hecha la fila a la que se baja.
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      slivers: [
        for (final (name, items) in sections)
          if (items.isNotEmpty) ...[
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 16 * k, side, 10 * k),
              sliver: SliverToBoxAdapter(
                child: Text(
                  name,
                  style: TextStyle(color: AppColorScheme.onBackground, fontSize: wide ? 19 * k : 18, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: side),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: wide ? 140 * k.clamp(0.85, 1.6) : 130,
                  mainAxisExtent: wide ? 88 * k + 116 : 200,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                ),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final item = items[i];
                  final autofocus = first && i == 0;
                  if (i == 0) first = false;
                  final size = wide ? 88 * k : 84.0;
                  return _RewardTile(
                    key: ValueKey('achievement-${item.id}'),
                    image: _Badge(item, frame: data.frames[item.rarity], size: size),
                    label: item.name ?? s.secretAchievement,
                    state: item,
                    title: item.title,
                    note: data.equipped.titleId == item.id ? s.wearing : null,
                    autofocus: autofocus,
                    onTap: () => unawaited(_openAchievement(item)),
                  );
                },
              ),
            ),
          ],
        const SliverToBoxAdapter(child: SizedBox(height: 48)),
      ],
    );
  }
}

class _RewardTile extends StatefulWidget {
  const _RewardTile({
    super.key,
    required this.image,
    required this.label,
    required this.state,
    required this.title,
    required this.note,
    required this.autofocus,
    required this.onTap,
  });

  final Widget image;
  final String label;
  final FluxerRewardState state;

  /// El título que da, si da alguno: se destaca en dorado.
  final String? title;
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
          color: _focused
              ? AppColorScheme.onSurface.withValues(alpha: 0.1)
              : widget.title != null
              ? _titleGold.withValues(alpha: state.owned ? 0.12 : 0.05)
              : null,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _focused
                ? AppColorScheme.accent
                : widget.title != null
                ? _titleGold.withValues(alpha: state.owned ? 0.7 : 0.3)
                : Colors.transparent,
            width: 2,
          ),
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
            if (widget.title case final title?) ...[
              const SizedBox(height: 4),
              Opacity(opacity: state.owned ? 1 : 0.65, child: _TitleTag(title, maxLines: 2)),
            ],
            const Spacer(),
            if (note != null)
              Text(
                note,
                style: TextStyle(color: AppColorScheme.accent, fontSize: 11, fontWeight: FontWeight.w700),
              )
            else if (!state.owned && state.progress != null)
              FluxerRewardProgress(state, compact: true),
          ],
        ),
      ),
    );
  }
}

const _titleGold = Color(0xFFFFC83C);

/// El título que da un logro, con su corona.
class _TitleTag extends StatelessWidget {
  const _TitleTag(this.title, {this.fontSize = 11, this.maxLines = 1});

  final String title;
  final double fontSize;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      Icon(Symbols.crown_rounded, size: fontSize + 4, color: _titleGold, fill: 1),
      Flexible(
        child: Text(
          title,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: _titleGold, fontSize: fontSize, fontWeight: FontWeight.w700),
        ),
      ),
    ],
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
              Flexible(
                child: Text(widget.label, style: TextStyle(color: AppColorScheme.onSurface, fontSize: 15)),
              ),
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
      child: fluxerFaded(
        achievement,
        Stack(
          fit: StackFit.expand,
          children: [
            if (image == null) trophy else FluxerAchievementImage(image, fallback: trophy),
            if (image != null && frame != null)
              OfflineAwareImage(imageUrl: frame!, fit: BoxFit.contain, errorWidget: (_, _, _) => const SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}
