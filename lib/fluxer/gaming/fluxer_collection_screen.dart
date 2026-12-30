// FluxerPlayer: «Recompensas» del modo Gaming: solo lo que ha conseguido,
// agrupado por tipo. Los tipos y lo que hay en cada uno los manda el Hub; aquí
// solo se sabe qué hacer al pulsar los que se pueden poner.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../preference/user_preferences.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../util/platform_detection.dart';
import '../fluxer_locks.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_trouble.dart';
import '../screensaver/fluxer_screensaver.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../server_message/fluxer_server_message.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_avatars_screen.dart';
import 'fluxer_gaming_page.dart';
import 'fluxer_rewards.dart';
import 'fluxer_rewards_loader.dart';
import 'quiz/fluxer_quiz_widgets.dart' show QuizChoice, QuizPressable, quizText;

class FluxerCollectionScreen extends StatefulWidget {
  const FluxerCollectionScreen({super.key});

  static const route = '/fluxer/achievements/collection';

  @override
  State<FluxerCollectionScreen> createState() => _FluxerCollectionScreenState();
}

class _FluxerCollectionScreenState extends State<FluxerCollectionScreen> with FluxerRewardsLoader {
  final _prefs = GetIt.instance<UserPreferences>();

  /// El tipo elegido arriba; null, todos.
  String? _type;

  String _name(FluxerCollectionGroup group, FluxerStrings s) => switch (group.type) {
    'avatar' => s.avatars,
    'screensaver' => s.screensavers,
    _ => group.name,
  };

  /// El vídeo que sale ahora de salvapantallas; null si es otro estilo.
  String? get _saverInUse {
    if (!_prefs.get(UserPreferences.screensaverEnabled) || FluxerScreensaver.chosen(_prefs.get) != FluxerScreensaver.videos) return null;
    return FluxerScreensaverVideos.video(
      _prefs.get(FluxerScreensaverVideos.categoryPreference),
      _prefs.get(FluxerScreensaverVideos.videoPreference),
    )?.youtubeId;
  }

  bool _inUse(FluxerCollectionGroup group, FluxerCollectionItem item) => switch (group.type) {
    'avatar' => rewards?.equipped.avatarId == item.id,
    'screensaver' => item.youtubeId != null && item.youtubeId == _saverInUse,
    _ => false,
  };

  void _open(FluxerCollectionGroup group, FluxerCollectionItem item) {
    if (group.type == 'avatar') {
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FluxerAvatarsScreen(selected: item.id))));
    } else {
      unawaited(_details(group, item));
    }
  }

  Future<void> _details(FluxerCollectionGroup group, FluxerCollectionItem item) async {
    final s = FluxerStrings.of(context);
    final saver = group.type == 'screensaver' && item.youtubeId != null;
    final inUse = _inUse(group, item);
    // En la web no hay salvapantallas de vídeo, y el Hub puede fijar cuál sale.
    final playable = FluxerScreensaver.supportsVideos;
    final canUse = saver && !inUse && playable && !fluxerIsLocked(FluxerScreensaver.preference.key);
    final note = inUse
        ? s.screensaverInUse
        : saver && !playable
        ? s.screensaverNotOnWeb
        : null;
    final use = await showFocusRestoringDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: AppColorScheme.surface,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Picture(item, shape: group.shape, width: group.wide ? 392 : 160),
                const SizedBox(height: 16),
                Text(item.name, textAlign: TextAlign.center, style: quizText(20, bold: true)),
                if (item.detail case final detail?) ...[
                  const SizedBox(height: 4),
                  Text(detail, textAlign: TextAlign.center, style: quizText(14, alpha: 0.75)),
                ],
                if (item.earnedAt case final date?) ...[
                  const SizedBox(height: 4),
                  Text(MaterialLocalizations.of(context).formatShortDate(date), style: quizText(13, alpha: 0.65)),
                ],
                if (note != null) ...[
                  const SizedBox(height: 12),
                  Text(note, textAlign: TextAlign.center, style: quizText(14)),
                ],
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (canUse) FluxerWizardButton(label: s.screensaverUse, filled: true, autofocus: true, onPressed: () => Navigator.pop(context, true)),
                    FluxerWizardButton(label: s.close, autofocus: !canUse, onPressed: () => Navigator.pop(context)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (use == true && mounted) await _useSaver(item.youtubeId!, s);
  }

  Future<void> _useSaver(String video, FluxerStrings s) async {
    String? category() => FluxerScreensaverVideos.categories.where((c) => c.videos.any((v) => v.youtubeId == video)).firstOrNull?.id;
    // Recién ganado, puede no haber llegado aún a este aparato.
    if (category() == null) await FluxerScreensaverVideos.refresh().catchError((_) {});
    final id = category();
    if (id == null) {
      showFluxerServerMessage(text: await FluxerTrouble.message(s, s.hubUnreachable));
      return;
    }
    Future<void> put<T>(Preference<T> pref, T value) async {
      if (_prefs.get(pref) != value) await _prefs.set(pref, value);
    }

    await put(FluxerScreensaverVideos.categoryPreference, id);
    await put(FluxerScreensaverVideos.videoPreference, video);
    await put(FluxerScreensaver.preference, FluxerScreensaver.videos);
    await put(UserPreferences.screensaverEnabled, true);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final data = rewards;
    return FluxerGamingPage(
      title: s.rewardsMenu,
      ready: data != null || rewardsFailed,
      builder: (context, size) => data == null ? rewardsWaiting(s) : _content(data, s, size),
    );
  }

  Widget _content(FluxerRewardsData data, FluxerStrings s, FluxerPageSize size) {
    final groups = data.collection;
    if (groups.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(size.side, 24, size.side, 0),
        child: Text(data.syncing ? s.rewardsSyncing : s.rewardsNone, style: quizText(15, alpha: 0.75)),
      );
    }
    if (!groups.any((g) => g.type == _type)) _type = null;
    final shown = [for (final g in groups) if (_type == null || g.type == _type) g];
    final k = size.s;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Con un solo tipo no hay nada que filtrar.
        if (groups.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(size.side, 10 * k, size.side, 4 * k),
            child: Row(
              spacing: 8,
              children: [
                QuizChoice(label: s.rewardsAll, selected: _type == null, onPressed: () => setState(() => _type = null)),
                for (final g in groups) QuizChoice(label: _name(g, s), selected: _type == g.type, onPressed: () => setState(() => _type = g.type)),
              ],
            ),
          ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              for (final (i, g) in shown.indexed) ...[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(size.side, (i == 0 ? 10 : 26) * k, size.side, 10 * k),
                  sliver: SliverToBoxAdapter(child: _header(_name(g, s), g.items.length, size)),
                ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: size.side),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: g.wide ? (size.wide ? 190 * k : 190) : (size.wide ? 74 * k : 72),
                      mainAxisExtent: g.wide ? _wideHeight(size) : (size.wide ? 70 * k : 68),
                      crossAxisSpacing: (g.wide ? 14 : 8) * k,
                      mainAxisSpacing: (g.wide ? 12 : 8) * k,
                    ),
                    itemCount: g.items.length,
                    itemBuilder: (context, n) => _Tile(
                      key: ValueKey('${g.type}-${g.items[n].id}'),
                      g.items[n],
                      group: g,
                      inUse: _inUse(g, g.items[n]),
                      autofocus: PlatformDetection.isTV && i == 0 && n == 0,
                      onPressed: () => _open(g, g.items[n]),
                    ),
                  ),
                ),
              ],
              SliverToBoxAdapter(child: SizedBox(height: 40 * k)),
            ],
          ),
        ),
      ],
    );
  }

  /// La miniatura 16:9 más ancha posible y dos líneas de texto.
  double _wideHeight(FluxerPageSize size) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return (size.wide ? 190 * size.s : 190) * 9 / 16 + 48 * scale;
  }

  Widget _header(String name, int count, FluxerPageSize size) => Row(
    spacing: 10 * size.s,
    children: [
      Text(name, style: quizText(math.max(15, 19 * size.s), bold: true)),
      Text('$count', style: quizText(math.max(13, 15 * size.s), alpha: 0.7)),
      Expanded(child: Divider(height: 1, color: AppColorScheme.onBackground.withValues(alpha: 0.25))),
    ],
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.item, {super.key, required this.group, required this.inUse, required this.autofocus, required this.onPressed});

  final FluxerCollectionItem item;
  final FluxerCollectionGroup group;
  final bool inUse, autofocus;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final accent = AppColorScheme.accent;
    final wide = group.wide;
    return QuizPressable(
      autofocus: autofocus,
      selected: inUse,
      onPressed: onPressed,
      builder: (focused, hovered) {
        final picture = Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: wide ? BoxShape.rectangle : BoxShape.circle,
                borderRadius: wide ? AppRadius.circular(10) : null,
                border: Border.all(width: 2.5, color: focused ? accent : accent.withValues(alpha: hovered ? 0.5 : 0)),
                boxShadow: [if (focused) BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 12)],
              ),
              child: _Picture(item, shape: group.shape),
            ),
            if (inUse)
              Positioned(
                right: wide ? 6 : 0,
                bottom: wide ? 6 : 0,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                    border: Border.all(color: AppColorScheme.background, width: 2),
                  ),
                  child: Icon(Icons.check_rounded, size: 12, color: AppColorScheme.onAccent),
                ),
              ),
            if (item.isNew)
              Positioned(
                right: wide ? 6 : 2,
                top: wide ? 6 : 2,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                    border: Border.all(color: AppColorScheme.background, width: 2),
                  ),
                ),
              ),
          ],
        );
        if (!wide) {
          return Semantics(
            label: item.name,
            child: Center(child: AspectRatio(aspectRatio: 1, child: picture)),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            picture,
            const SizedBox(height: 3),
            Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: quizText(13.5, bold: true).copyWith(height: 1.2)),
            if (item.detail case final detail?)
              Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: quizText(12, alpha: 0.7).copyWith(height: 1.2)),
          ],
        );
      },
    );
  }
}

/// En círculo o en 16:9.
class _Picture extends StatelessWidget {
  const _Picture(this.item, {required this.shape, this.width});

  final FluxerCollectionItem item;
  final String shape;

  /// Null: lo que haya.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final wide = shape == 'wide';
    Widget empty(BuildContext _) => ColoredBox(
      color: AppColorScheme.accent.withValues(alpha: 0.2),
      child: Center(child: Icon(Icons.redeem_rounded, color: AppColorScheme.onBackground.withValues(alpha: 0.6))),
    );
    final url = item.imageUrl;
    final image = SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: wide ? 16 / 9 : 1,
        child: url == null ? empty(context) : OfflineAwareImage(imageUrl: url, fit: BoxFit.cover, placeholder: (c, _) => empty(c), errorWidget: (c, _, _) => empty(c)),
      ),
    );
    return wide ? ClipRRect(borderRadius: AppRadius.circular(7), child: image) : ClipOval(child: image);
  }
}
