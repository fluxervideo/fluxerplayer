// FluxerPlayer: «Resumen» del modo Gaming. Con los mismos datos que logros y
// avatares: no pide nada más al Hub. Cada cosa lleva a su pantalla.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/offline_aware_image.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../platforms/fluxer_platform_dialogs.dart';
import 'fluxer_achievement_image.dart';
import 'fluxer_avatars_screen.dart';
import 'fluxer_gaming_page.dart';
import 'fluxer_rewards.dart';
import 'fluxer_rewards_loader.dart';
import 'fluxer_rewards_screen.dart';
import 'quiz/fluxer_quiz_widgets.dart';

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
      _Count(s.achievements, data.achievements, autofocus: true, onPressed: () => _push(const FluxerRewardsScreen())),
      _Count(s.avatars, avatars, onPressed: () => _push(const FluxerAvatarsScreen())),
    ];
    final titles = [...data.achievements.where((a) => a.owned && a.title != null)];
    return ListView(
      padding: EdgeInsets.fromLTRB(size.side, 16, size.side, 48),
      children: [
        if (data.syncing)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(s.rewardsSyncing, style: _text(14, alpha: 0.75)),
          ),
        if (size.wide) Row(spacing: 12, children: [for (final c in counts) Expanded(child: c)]) else Column(spacing: 12, children: counts),
        _title(s.wearingNow),
        _Panel(
          focusable: false,
          child: avatar == null && worn.title == null && worn.badge == null
              ? Text(s.wearingNothing, style: _text(14, alpha: 0.75))
              : Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (avatar != null)
                      _Worn(
                        onPressed: () => _push(FluxerAvatarsScreen(selected: avatar.id)),
                        child: _picture(avatar.imageUrl, 56, Icons.face_rounded),
                      ),
                    if (worn.title != null)
                      _Worn(
                        onPressed: titles.isEmpty ? null : () => unawaited(_chooseTitle(titles, worn.titleId)),
                        child: Text(worn.title!, style: _text(18, bold: true).copyWith(color: const Color(0xFFFFC83C))),
                      ),
                    if (worn.badge case final b?)
                      _Worn(
                        onPressed: () => _push(const FluxerRewardsScreen()),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 8,
                          children: [
                            FluxerMedal(rarity: b.rarity, imageUrl: b.imageUrl, frameUrl: b.frameUrl ?? data.frames[b.rarity], size: 56),
                            Flexible(child: Text(b.name, style: _text(14))),
                          ],
                        ),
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
                    Expanded(
                      child: _Progress(name: n.name, detail: n.how, part: n.state.progress!, count: '${n.state.current ?? 0}/${n.state.target}'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  /// Encima de esta, para volver aquí.
  void _push(Widget page) => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)));

  /// Lo mismo que el título de «Mi cuenta».
  Future<void> _chooseTitle(List<FluxerAchievement> titles, int? current) async {
    final s = FluxerStrings.of(context);
    final picked = await showFluxerOptions<int>(
      context,
      title: s.titlePick,
      selected: current ?? 0,
      options: [(0, s.titleNone, null), for (final a in titles) (a.id, a.title!, null)],
    );
    if (picked == null || picked == (current ?? 0) || !mounted) return;
    await equipReward({'achievement_id': picked == 0 ? null : picked});
  }
}

/// Lo que lleva puesto, cada cosa por separado.
class _Worn extends StatelessWidget {
  const _Worn({required this.onPressed, required this.child});

  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => QuizPressable(
    onPressed: onPressed,
    builder: (focused, hovered) => Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: hovered ? AppColorScheme.onBackground.withValues(alpha: 0.08) : null,
        borderRadius: AppRadius.circular(12),
        border: Border.all(color: focused ? AppColorScheme.onBackground : Colors.transparent, width: 1.5),
      ),
      child: child,
    ),
  );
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
        : ClipOval(
            child: OfflineAwareImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, _, _) => fallback),
          ),
  );
}

/// Se puede enfocar para bajar por la página con el mando; con [onPressed],
/// además, se pulsa.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.autofocus = false, this.focusable = true, this.onPressed});

  final Widget child;
  final bool autofocus;

  /// Sin foco propio: lo llevan las cosas de dentro.
  final bool focusable;
  final VoidCallback? onPressed;

  Widget _box(bool focused, bool hovered) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColorScheme.accent.withValues(alpha: hovered ? 0.18 : 0.1),
      borderRadius: AppRadius.circular(14),
      border: Border.all(color: focused ? AppColorScheme.onBackground : AppColorScheme.onBackground.withValues(alpha: 0.12), width: 1.5),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    if (!focusable) return _box(false, false);
    if (onPressed case final onPressed?) {
      return QuizPressable(autofocus: autofocus && PlatformDetection.isTV, onPressed: onPressed, builder: _box);
    }
    return Focus(
      autofocus: autofocus && PlatformDetection.isTV,
      onFocusChange: (f) {
        if (f) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200));
      },
      child: Builder(builder: (context) => _box(Focus.of(context).hasFocus, false)),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.all, {this.autofocus = false, required this.onPressed});

  final String label;
  final List<FluxerRewardState> all;
  final bool autofocus;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final owned = all.where((a) => a.owned).length;
    final part = all.isEmpty ? 0.0 : owned / all.length;
    return _Panel(
      autofocus: autofocus,
      onPressed: onPressed,
      child: _Progress(name: label, detail: FluxerStrings.of(context).rewardsCount(owned, all.length), part: part, count: '${(part * 100).floor()} %'),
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
