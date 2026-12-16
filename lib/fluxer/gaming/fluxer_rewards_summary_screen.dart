// FluxerPlayer: «Resumen» y «Progreso por títulos» del modo Gaming. Con los
// mismos datos que logros y avatares: no piden nada más al Hub.

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/offline_aware_image.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import 'fluxer_achievement_image.dart';
import 'fluxer_gaming_page.dart';
import 'fluxer_rewards.dart';
import 'fluxer_rewards_loader.dart';
import 'fluxer_rewards_screen.dart';

TextStyle _text(double size, {bool bold = false, double alpha = 1}) => TextStyle(
  color: AppColorScheme.onBackground.withValues(alpha: alpha),
  fontSize: size,
  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
);

class FluxerRewardsSummaryScreen extends StatefulWidget {
  const FluxerRewardsSummaryScreen({super.key});

  static const route = '${FluxerRewardsScreen.route}/summary';

  @override
  State<FluxerRewardsSummaryScreen> createState() => _FluxerRewardsSummaryScreenState();
}

class _FluxerRewardsSummaryScreenState extends State<FluxerRewardsSummaryScreen> with FluxerRewardsLoader {
  static const _nearest = 6;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final data = rewards;
    return FluxerGamingPage(
      title: s.rewardsSummary,
      ready: data != null || rewardsFailed,
      builder: (context, size) => data == null ? rewardsWaiting(s) : _content(data, s, size),
    );
  }

  Widget _content(FluxerRewardsData data, FluxerStrings s, FluxerPageSize size) {
    final avatars = [for (final p in data.packs) ...p.avatars];
    final worn = data.equipped;
    final avatar = avatars.where((a) => a.id == worn.avatarId).firstOrNull;
    final near = <({String name, String? how, String? image, FluxerRewardState state})>[
      for (final a in data.achievements)
        if (!a.owned && !a.secret && (a.progress ?? 0) > 0) (name: a.name ?? '', how: a.description, image: a.imageUrl, state: a),
      for (final a in avatars)
        if (!a.owned && !a.secret && (a.progress ?? 0) > 0) (name: a.name, how: a.how, image: a.imageUrl, state: a),
    ]..sort((a, b) => b.state.progress!.compareTo(a.state.progress!));

    final counts = [
      _Count(s.achievements, data.achievements, autofocus: true),
      _Count(s.avatars, avatars),
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(size.side, 16, size.side, 48),
      children: [
        if (data.syncing) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(s.rewardsSyncing, style: _text(14, alpha: 0.75))),
        if (size.wide)
          Row(spacing: 12, children: [for (final c in counts) Expanded(child: c)])
        else
          Column(spacing: 12, children: counts),
        _title(s.wearingNow),
        _Panel(
          child: avatar == null && worn.title == null && worn.badges.isEmpty
              ? Text(s.wearingNothing, style: _text(14, alpha: 0.75))
              : Wrap(
                  spacing: 18,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (avatar != null) _picture(avatar.imageUrl, 56, Icons.face_rounded),
                    if (worn.title != null) Text(worn.title!, style: _text(18, bold: true).copyWith(color: const Color(0xFFFFC83C))),
                    for (final b in worn.badges)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: [
                          _picture(b.imageUrl, 40, Icons.emoji_events_rounded, color: fluxerRarityColor(b.rarity)),
                          Flexible(child: Text(b.name, style: _text(14))),
                        ],
                      ),
                  ],
                ),
        ),
        if (near.isNotEmpty) ...[
          _title(s.almostThere),
          for (final n in near.take(_nearest))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _Panel(
                child: Row(
                  spacing: 14,
                  children: [
                    _picture(n.image, 48, Icons.emoji_events_rounded),
                    Expanded(child: _Progress(name: n.name, detail: n.how, part: n.state.progress!, count: '${n.state.current ?? 0}/${n.state.target}')),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Cada pack de avatares (una serie, una saga…): cuánto lleva y qué le falta.
class FluxerRewardsProgressScreen extends StatefulWidget {
  const FluxerRewardsProgressScreen({super.key});

  static const route = '${FluxerRewardsScreen.route}/progress';

  @override
  State<FluxerRewardsProgressScreen> createState() => _FluxerRewardsProgressScreenState();
}

class _FluxerRewardsProgressScreenState extends State<FluxerRewardsProgressScreen> with FluxerRewardsLoader {
  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final data = rewards;
    return FluxerGamingPage(
      title: s.rewardsByTitle,
      ready: data != null || rewardsFailed,
      builder: (context, size) => data == null ? rewardsWaiting(s) : _content(data, s, size),
    );
  }

  Widget _content(FluxerRewardsData data, FluxerStrings s, FluxerPageSize size) {
    // Los empezados primero, de más a menos; los completos, al final.
    final packs = [
      for (final p in data.packs)
        if (p.avatars.isNotEmpty) (pack: p, owned: p.avatars.where((a) => a.owned).length, next: _next(p.avatars)),
    ];
    double rank(({FluxerRewardAvatar? next, int owned, ({List<FluxerRewardAvatar> avatars, String? description, String name}) pack}) p) =>
        p.owned == p.pack.avatars.length ? -1 : p.owned / p.pack.avatars.length + (p.next?.progress ?? 0) / p.pack.avatars.length;
    packs.sort((a, b) => rank(b).compareTo(rank(a)));
    if (packs.isEmpty) return Center(child: Text(s.rewardsByTitleNone, style: _text(15, alpha: 0.75)));
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(size.side, 16, size.side, 48),
      itemCount: packs.length,
      itemBuilder: (context, i) {
        final (:pack, :owned, :next) = packs[i];
        final total = pack.avatars.length;
        final picture = pack.avatars.where((a) => a.owned).firstOrNull ?? pack.avatars.where((a) => !a.secret).firstOrNull;
        final progress = next?.target == null ? '' : ' (${next!.current ?? 0}/${next.target})';
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _Panel(
            autofocus: i == 0,
            child: Row(
              spacing: 14,
              children: [
                if (picture == null)
                  _picture(null, 52, Icons.question_mark_rounded)
                else
                  fluxerFaded(picture, _picture(picture.imageUrl, 52, Icons.face_rounded)),
                Expanded(
                  child: _Progress(
                    name: pack.name,
                    detail: owned == total
                        ? s.completed
                        : next?.how == null
                        ? null
                        : '${next!.how}$progress',
                    part: owned / total,
                    count: '$owned/$total',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// El que tiene más cerca.
  static FluxerRewardAvatar? _next(List<FluxerRewardAvatar> avatars) {
    final missing = [...avatars.where((a) => !a.owned && !a.secret && a.how != null)]
      ..sort((a, b) => (b.progress ?? 0).compareTo(a.progress ?? 0));
    return missing.firstOrNull;
  }
}

Widget _title(String text) => Padding(
  padding: const EdgeInsets.only(top: 22, bottom: 10),
  child: Text(text, style: _text(18, bold: true)),
);

Widget _picture(String? url, double size, IconData icon, {Color? color}) {
  final fallback = Icon(icon, size: size * 0.7, color: color ?? AppColorScheme.accent);
  return SizedBox.square(
    dimension: size,
    child: url == null || url.isEmpty
        ? fallback
        : color != null
        ? FluxerAchievementImage(url, fallback: fallback)
        : ClipOval(child: OfflineAwareImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, _, _) => fallback)),
  );
}

/// Se puede enfocar para bajar por la página con el mando.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.autofocus = false});

  final Widget child;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: autofocus && PlatformDetection.isTV,
    onFocusChange: (f) {
      if (f) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200));
    },
    child: Builder(
      builder: (context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColorScheme.accent.withValues(alpha: 0.1),
          borderRadius: AppRadius.circular(14),
          border: Border.all(
            color: Focus.of(context).hasFocus ? AppColorScheme.onBackground : AppColorScheme.onBackground.withValues(alpha: 0.12),
            width: 1.5,
          ),
        ),
        child: child,
      ),
    ),
  );
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.all, {this.autofocus = false});

  final String label;
  final List<FluxerRewardState> all;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final owned = all.where((a) => a.owned).length;
    final part = all.isEmpty ? 0.0 : owned / all.length;
    return _Panel(
      autofocus: autofocus,
      child: _Progress(
        name: label,
        detail: FluxerStrings.of(context).rewardsCount(owned, all.length),
        part: part,
        count: '${(part * 100).floor()} %',
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.name, required this.detail, required this.part, required this.count});

  final String name;
  final String? detail;
  final double part;
  final String count;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Row(
        spacing: 12,
        children: [
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: _text(16, bold: true)),
          ),
          Text(count, style: _text(15, bold: true)),
        ],
      ),
      if (detail != null) Text(detail!, maxLines: 2, overflow: TextOverflow.ellipsis, style: _text(13, alpha: 0.75)),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: part,
          minHeight: 6,
          color: AppColorScheme.accent,
          backgroundColor: AppColorScheme.onBackground.withValues(alpha: 0.15),
        ),
      ),
    ],
  );
}
