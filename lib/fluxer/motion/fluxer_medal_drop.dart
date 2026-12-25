// FluxerPlayer: al ganar un logro, la medalla cae girando con confeti y se
// cuenta cuántos lleva. No coge el foco y se va sola.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/offline_aware_image.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_achievement_image.dart';
import '../gaming/fluxer_rewards.dart';
import '../sound/fluxer_sounds.dart';
import 'fluxer_count.dart';
import 'fluxer_motion.dart';

/// Lo que se enseña: lo último ganado y cómo va.
typedef FluxerMedalNews = ({String name, String? detail, String? imageUrl, String? rarity, String? frameUrl, bool medal, int more, int owned, int total});

OverlayEntry? _shown;

/// De las [won] recién ganadas, la última; si un logro ha traído además su
/// premio, el logro. Null: no se sabe cuál es.
FluxerMedalNews? fluxerMedalNews(FluxerRewardsData data, int won) {
  final long = DateTime(2000);
  DateTime at(DateTime? value) => value ?? long;
  final achievement = (data.achievements.where((a) => a.owned && a.isNew).toList()..sort((a, b) => at(b.wonAt).compareTo(at(a.wonAt)))).firstOrNull;
  final other = ([
    for (final group in data.collection)
      for (final item in group.items)
        if (item.isNew) (wide: group.wide, item: item),
  ]..sort((a, b) => at(b.item.earnedAt).compareTo(at(a.item.earnedAt)))).firstOrNull;
  final more = math.max(0, won - 1);
  final owned = data.achievements.where((a) => a.owned).length;
  final total = data.achievements.length;
  if (achievement != null && (other == null || !at(achievement.wonAt).add(const Duration(minutes: 2)).isBefore(at(other.item.earnedAt)))) {
    return (
      name: achievement.name ?? '',
      detail: achievement.description,
      imageUrl: achievement.imageUrl,
      rarity: achievement.rarity,
      frameUrl: data.frames[achievement.rarity],
      medal: true,
      more: more,
      owned: owned,
      total: total,
    );
  }
  if (other == null) return null;
  return (
    name: other.item.name,
    detail: other.item.detail,
    imageUrl: other.wide ? null : other.item.imageUrl,
    rarity: null,
    frameUrl: null,
    medal: false,
    more: more,
    owned: owned,
    total: total,
  );
}

bool showFluxerMedal(OverlayState overlay, FluxerMedalNews news) {
  if (!overlay.mounted) return false;
  if (_shown?.mounted ?? false) _shown!.remove();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => FluxerMedalDrop(
      news: news,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (identical(_shown, entry)) _shown = null;
      },
    ),
  );
  _shown = entry;
  overlay.insert(entry);
  FluxerSounds.play(FluxerSound.achievement);
  return true;
}

class FluxerMedalDrop extends StatefulWidget {
  const FluxerMedalDrop({super.key, required this.news, required this.onDone});

  final FluxerMedalNews news;
  final VoidCallback onDone;

  @override
  State<FluxerMedalDrop> createState() => _FluxerMedalDropState();
}

class _FluxerMedalDropState extends State<FluxerMedalDrop> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 5600))
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone();
    })
    ..forward();
  late final _confetti = _Confetti(_time);

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  double _at(int from, int to) => ((_time.value * 5600 - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final news = widget.news;
    final s = FluxerStrings.of(context);
    final size = MediaQuery.sizeOf(context);
    final big = size.shortestSide >= 600;
    final medal = big ? 118.0 : 92.0;
    final trophy = Icon(Icons.emoji_events_rounded, size: medal * 0.75, color: const Color(0xFFE8B84A));
    final image = news.medal
        ? FluxerMedal(rarity: news.rarity, imageUrl: news.imageUrl, frameUrl: news.frameUrl, size: medal)
        : news.imageUrl == null
            ? Center(child: trophy)
            : ClipOval(child: OfflineAwareImage(imageUrl: news.imageUrl!, fit: BoxFit.cover, errorWidget: (_, _, _) => Center(child: trophy)));
    final card = Container(
      constraints: BoxConstraints(maxWidth: big ? 460 : size.width - 32),
      margin: EdgeInsets.only(top: medal * 0.5),
      padding: EdgeInsets.fromLTRB(28, medal * 0.56, 28, 18),
      decoration: BoxDecoration(
        color: Color.alphaBlend(AppColorScheme.accent.withValues(alpha: 0.08), AppColorScheme.surface).withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8B84A).withValues(alpha: 0.7), width: 1.5),
        boxShadow: const [BoxShadow(blurRadius: 34, color: Colors.black54)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Text(news.medal ? s.medalWon : s.rewardsNewTitle, style: TextStyle(fontSize: big ? 15 : 13, fontWeight: FontWeight.w700, color: const Color(0xFFE8B84A))),
          Text(
            news.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: big ? 24 : 19, height: 1.15, fontWeight: FontWeight.w800, color: AppColorScheme.onSurface),
          ),
          if (news.detail case final detail? when detail.isNotEmpty)
            Text(
              detail,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: big ? 15 : 13, height: 1.3, color: AppColorScheme.onSurface.withValues(alpha: 0.8)),
            ),
          if (news.medal && news.total > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: FluxerCount(
                from: math.max(0, news.owned - news.more - 1),
                value: news.owned,
                delay: const Duration(milliseconds: 1100),
                builder: (_, owned) => Text(
                  s.rewardsCount(owned, news.total),
                  style: TextStyle(fontSize: big ? 15 : 13, fontWeight: FontWeight.w700, color: AppColorScheme.onSurface),
                ),
              ),
            ),
          if (news.more > 0) Text(s.medalMore(news.more), style: TextStyle(fontSize: big ? 14 : 12.5, color: AppColorScheme.onSurface.withValues(alpha: 0.8))),
        ],
      ),
    );
    return Positioned.fill(
      child: IgnorePointer(
        child: ExcludeFocus(
          child: Semantics(
            liveRegion: true,
            label: '${s.rewardsNewTitle} ${news.name}',
            excludeSemantics: true,
            child: Material(
              type: MaterialType.transparency,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Stack(
                  children: [
                    Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _confetti))),
                    Positioned(
                      top: MediaQuery.paddingOf(context).top + (big ? 40 : 16),
                      left: 16,
                      right: 16,
                      child: Center(
                        child: AnimatedBuilder(
                          animation: _time,
                          builder: (_, _) {
                            final fall = Curves.bounceOut.transform(_at(0, 900));
                            final turn = Curves.easeOutCubic.transform(_at(0, 1100));
                            final open = Curves.easeOutBack.transform(_at(450, 850));
                            return Opacity(
                              opacity: 1 - _at(5200, 5600),
                              child: Stack(
                                alignment: Alignment.topCenter,
                                clipBehavior: Clip.none,
                                children: [
                                  Opacity(
                                    opacity: _at(450, 700),
                                    child: Transform.scale(scale: 0.85 + 0.15 * open, alignment: Alignment.topCenter, child: card),
                                  ),
                                  Transform.translate(
                                    offset: Offset(0, -(1 - fall) * (big ? 260 : 190)),
                                    child: Transform(
                                      alignment: Alignment.center,
                                      transform: Matrix4.identity()
                                        ..setEntry(3, 2, 0.0015)
                                        ..rotateY((1 - turn) * math.pi * 6),
                                      child: _glint(SizedBox.square(dimension: medal, child: image)),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// El brillo que cruza la medalla al pararse.
  Widget _glint(Widget child) {
    final t = _at(1200, 1900);
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (rect) => fluxerSweep(t, t <= 0 || t >= 1 ? 0 : 0.85).createShader(rect),
      child: child,
    );
  }
}

class _Confetti extends CustomPainter {
  _Confetti(this.time) : super(repaint: time);

  final Animation<double> time;

  static const _colors = [Color(0xFFE8B84A), Color(0xFFE5344A), Color(0xFF3FA7FF), Color(0xFF55D98B), Colors.white];
  static final _pieces = () {
    final random = math.Random(5);
    return [
      for (var i = 0; i < 46; i++)
        (
          way: -math.pi / 2 + (random.nextDouble() - 0.5) * 2.6,
          speed: 190 + random.nextDouble() * 330,
          spin: (random.nextDouble() - 0.5) * 16,
          size: 5 + random.nextDouble() * 5,
          color: _colors[i % _colors.length],
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    // Sale cuando la medalla toca abajo.
    final t = time.value * 5.6 - 0.42;
    if (t <= 0 || t >= 2.6) return;
    final from = Offset(size.width / 2, size.shortestSide >= 600 ? 110 : 80);
    final paint = Paint();
    for (final piece in _pieces) {
      final slow = 1 - math.exp(-2.2 * t);
      final at = from + Offset(math.cos(piece.way), math.sin(piece.way)) * (piece.speed * slow / 1.4) + Offset(0, 170 * t * t);
      paint.color = piece.color.withValues(alpha: (1 - (t - 1.6)).clamp(0.0, 1.0));
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(piece.spin * t)
        ..drawRect(Rect.fromCenter(center: Offset.zero, width: piece.size, height: piece.size * (0.25 + 0.75 * math.cos(piece.spin * t).abs())), paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => false;
}
