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
import 'fluxer_gaming_links.dart';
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
  Future<void> _openAchievement(FluxerAchievement a) => showFocusRestoringDialog<void>(
    context: context,
    builder: (_) => _AchievementDialog(
      achievement: a,
      frame: rewards!.frames[a.rarity],
      equipped: () => rewards!.equipped,
      equip: (body) async => mounted && await equipReward(body),
    ),
  );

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
    final (:side, :wide, s: k, :width, height: _) = page;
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
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 12 * k, side, 4 * k),
          sliver: SliverToBoxAdapter(child: FluxerGamingLinks(width: width - side * 2, scale: k)),
        ),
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
                  mainAxisExtent: wide ? 88 * k + 130 : 214,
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
                    note: data.equipped.titleId == item.id || data.equipped.badge?.id == item.id ? s.wearing : null,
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

  /// El título que da, si da alguno.
  final String? title;
  final String? note;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  State<_RewardTile> createState() => _RewardTileState();
}

class _RewardTileState extends State<_RewardTile> {
  bool _focused = false;
  bool _hovered = false;

  /// Con el mando o con el ratón, se ve igual.
  bool get _lit => _focused || _hovered;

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
      onHover: (over) => setState(() => _hovered = over),
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
        decoration: BoxDecoration(
          color: _lit ? AppColorScheme.onSurface.withValues(alpha: 0.1) : null,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _lit ? AppColorScheme.accent : Colors.transparent, width: 2),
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
              Opacity(opacity: state.owned ? 1 : 0.65, child: _TitleTag(title)),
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

/// El título que da un logro: «Título:» y la frase entre comillas, en cursiva,
/// para que no se confunda con el nombre, que a veces es el mismo.
class _TitleTag extends StatelessWidget {
  const _TitleTag(this.title, {this.fontSize = 11});

  final String title;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: '${FluxerStrings.of(context).titleLabel} ',
      style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.6), fontSize: fontSize, height: 1.2),
      children: [
        TextSpan(
          text: '«$title»',
          style: TextStyle(color: AppColorScheme.onSurface, fontStyle: FontStyle.italic, fontWeight: FontWeight.w600),
        ),
      ],
    ),
    maxLines: 3,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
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

/// Un logro abierto: cómo se gana y, si ya es suyo, ponerse la medalla y el
/// título. Cada cosa se guarda al pulsarla, sin cerrar.
class _AchievementDialog extends StatefulWidget {
  const _AchievementDialog({required this.achievement, required this.frame, required this.equipped, required this.equip});

  final FluxerAchievement achievement;
  final String? frame;

  /// Lo que lleva puesto ahora, según el Hub.
  final FluxerEquipped Function() equipped;
  final Future<bool> Function(Map<String, dynamic> body) equip;

  @override
  State<_AchievementDialog> createState() => _AchievementDialogState();
}

class _AchievementDialogState extends State<_AchievementDialog> {
  FluxerAchievement get _a => widget.achievement;

  late bool _badge = _wearsBadge;
  late bool _title = _wearsTitle;

  bool get _wearsBadge => widget.equipped().badge?.id == _a.id;
  bool get _wearsTitle => widget.equipped().titleId == _a.id;

  /// De uno en uno, para que pulsar deprisa no pierda ningún cambio.
  Future<void> _saving = Future.value();

  void _save(Map<String, dynamic> body) => _saving = _saving.then((_) async {
    final saved = await widget.equip(body);
    if (!mounted) return;
    // Si no se ha podido, lo que de verdad lleva.
    setState(() {
      if (!saved) {
        _badge = _wearsBadge;
        _title = _wearsTitle;
      }
    });
  });

  void _toggleBadge() {
    setState(() => _badge = !_badge);
    _save({'badges': [if (_badge) _a.id]});
  }

  void _toggleTitle() {
    setState(() => _title = !_title);
    _save({'achievement_id': _title ? _a.id : null});
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final a = _a;
    final title = a.title;
    final text = a.secret ? s.secretAchievementHint : a.description;
    final worn = widget.equipped();
    final otherBadge = worn.badge != null && worn.badge!.id != a.id ? worn.badge!.name : null;
    final otherTitle = worn.titleId != null && worn.titleId != a.id ? worn.title : null;
    return Dialog(
      backgroundColor: AppColorScheme.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Con los interruptores, más pequeña: que quepa todo en la tele.
              _Badge(a, frame: widget.frame, size: a.owned ? 120 : 160),
              const SizedBox(height: 16),
              Text(
                a.name ?? s.secretAchievement,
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
              if (!a.owned && title != null) ...[const SizedBox(height: 12), _TitleTag(title, fontSize: 14)],
              if (!a.owned && a.progress != null) ...[const SizedBox(height: 16), FluxerRewardProgress(a)],
              if (a.owned) ...[
                const SizedBox(height: 18),
                _WearRow(
                  icon: Icons.emoji_events_rounded,
                  color: fluxerRarityColor(a.rarity),
                  label: s.wearBadge,
                  detail: !_badge && otherBadge != null ? s.wearReplaces(otherBadge) : s.wearBadgeWhere,
                  value: _badge,
                  autofocus: true,
                  onToggle: _toggleBadge,
                ),
                if (title != null) ...[
                  const SizedBox(height: 8),
                  _WearRow(
                    icon: Symbols.crown_rounded,
                    color: AppColorScheme.onSurface,
                    label: s.wearTitle(title),
                    detail: !_title && otherTitle != null ? s.wearReplaces(otherTitle) : s.wearTitleWhere,
                    value: _title,
                    onToggle: _toggleTitle,
                  ),
                ],
              ],
              const SizedBox(height: 20),
              FluxerWizardButton(label: s.close, autofocus: !a.owned, onPressed: () => Navigator.pop(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Algo que se lleva puesto o no, con su interruptor.
class _WearRow extends StatefulWidget {
  const _WearRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.detail,
    required this.value,
    required this.onToggle,
    this.autofocus = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String detail;
  final bool value;
  final VoidCallback onToggle;
  final bool autofocus;

  @override
  State<_WearRow> createState() => _WearRowState();
}

class _WearRowState extends State<_WearRow> {
  bool _focused = false;
  bool _hovered = false;

  /// Con el mando o con el ratón, se ve igual.
  bool get _lit => _focused || _hovered;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: widget.autofocus,
    onFocusChange: (v) {
      setState(() => _focused = v);
      if (v) unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
    },
    onKeyEvent: (_, event) {
      if (!isActivateKey(event)) return KeyEventResult.ignored;
      widget.onToggle();
      return KeyEventResult.handled;
    },
    child: Semantics(
      toggled: widget.value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggle,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColorScheme.onSurface.withValues(alpha: _lit ? 0.12 : 0.05),
              borderRadius: AppRadius.circular(12),
              border: Border.all(color: _lit ? AppColorScheme.accent : Colors.transparent, width: 2),
            ),
            child: Row(
              spacing: 12,
              children: [
                Icon(widget.icon, size: 26, color: widget.color, fill: 1),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.label,
                        style: TextStyle(color: AppColorScheme.onSurface, fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        widget.detail,
                        style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.65), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                ExcludeFocus(child: IgnorePointer(child: Switch(value: widget.value, onChanged: (_) {}))),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// La imagen del logro con el marco de su rareza encima; sin imagen, un trofeo.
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
