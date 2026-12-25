// FluxerPlayer: los botones que unen los logros y el quiz: desde cada pantalla
// se llega a las demás.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../fluxer_strings.dart';
import 'fluxer_avatars_screen.dart';
import 'fluxer_collection_screen.dart';
import 'fluxer_gaming.dart';
import 'fluxer_rewards_screen.dart';
import 'fluxer_rewards_summary_screen.dart';
import 'quiz/fluxer_quiz.dart';
import 'quiz/fluxer_quiz_screen.dart';
import 'quiz/fluxer_quiz_widgets.dart';

class FluxerGamingLinks extends StatelessWidget {
  const FluxerGamingLinks({super.key, required this.width, this.scale = 1, this.fromQuiz = false, this.low = false});

  final double width;
  final double scale;

  /// En la pantalla del quiz, que ya tiene su clasificación.
  final bool fromQuiz;

  /// Bajos: el icono al lado del texto.
  final bool low;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final links = [
      if (FluxerGaming.enabled) ...[
        if (fromQuiz) (Icons.emoji_events_rounded, s.myAchievements, FluxerRewardsScreen.route),
        (Icons.donut_large_rounded, s.rewardsSummary, FluxerRewardsSummaryScreen.route),
        (Icons.redeem_rounded, s.rewardsMenu, FluxerCollectionScreen.route),
        (Icons.face_rounded, s.myAvatars, FluxerAvatarsScreen.route),
      ],
      if (FluxerQuiz.offered && !fromQuiz) ...[
        (Icons.leaderboard_rounded, s.quizRanking, FluxerQuizRankingScreen.route),
        (Icons.sports_esports_rounded, s.quiz, FluxerQuizScreen.route),
      ],
    ];
    // Todos en una línea si caben; si no, en filas iguales.
    const gap = 10.0;
    final fit = math.max(2, ((width + gap) / (140 * scale.clamp(0.85, 1.4) + gap)).floor());
    final columns = links.length <= fit ? links.length : math.min(fit, (links.length / 2).ceil());
    final each = (width - gap * (columns - 1)) / columns - 0.01;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final (icon, label, route) in links)
          QuizPressable(
            key: ValueKey('gaming-link-$route'),
            onPressed: () => unawaited(context.push(route)),
            builder: (focused, hovered) {
              final on = AppColorScheme.onBackground;
              final big = math.max(24.0, 30 * scale);
              return Container(
                width: each,
                constraints: low ? null : BoxConstraints(minHeight: math.max(76, 92 * scale)),
                height: low ? 52 * scale : null,
                padding: low ? EdgeInsets.symmetric(horizontal: 8 * scale) : const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                decoration: BoxDecoration(
                  color: on.withValues(alpha: focused || hovered ? 0.2 : 0.09),
                  borderRadius: AppRadius.circular(12),
                  border: Border.all(color: focused ? on : on.withValues(alpha: 0.18), width: 2),
                ),
                child: low
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          spacing: 8 * scale,
                          children: [
                            Icon(icon, size: 24 * scale, color: const Color(0xFFFFC83C)),
                            Text(label, maxLines: 1, style: quizText(math.max(12, 15 * scale)).copyWith(fontWeight: FontWeight.w600)),
                          ],
                        ),
                      )
                    : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(icon, size: big, color: const Color(0xFFFFC83C)),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: quizText(math.max(13, 15 * scale)).copyWith(fontWeight: FontWeight.w600, height: 1.2),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
