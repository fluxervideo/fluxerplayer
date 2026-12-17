// FluxerPlayer: bajo el nombre del usuario en la barra lateral, lo que
// lleva puesto (modo Gaming) y el primer grupo del cliente en el Hub.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../preference/user_preferences.dart';
import '../../ui/widgets/marquee_text.dart';
import '../gaming/fluxer_gaming.dart';
import '../gaming/fluxer_achievement_image.dart';
import '../gaming/fluxer_rewards.dart';
import '../gaming/fluxer_rewards_screen.dart' show fluxerRarityColor;
import '../hub/fluxer_hub_client.dart';

class FluxerSidebarUserTags extends StatefulWidget {
  const FluxerSidebarUserTags({super.key, required this.userId, this.onLight = false});

  final String? userId;

  /// Sobre el fondo blanco del foco en la tele.
  final bool onLight;

  @override
  State<FluxerSidebarUserTags> createState() => _FluxerSidebarUserTagsState();
}

class _FluxerSidebarUserTagsState extends State<FluxerSidebarUserTags> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FluxerSidebarUserTags old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId) _load();
  }

  // Si ahora no contesta, el Hub se vuelve a mirar solo cada poco y la etiqueta sale entonces.
  Future<void> _load() async {
    try {
      await FluxerHubClient.instance.me();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: FluxerHubClient.groups,
        builder: (context, _, _) {
          final group = FluxerHubClient.groupOf(FluxerHubClient.activeOwner);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 2),
              FluxerAchievementLabel(onLight: widget.onLight, showBadge: false),
              if (group != null) ...[
                const SizedBox(height: 4),
                FluxerGroupBadge(group, onLight: widget.onLight),
              ],
            ],
          );
        },
      );
}

/// El título y la medalla que lleva puestos, en modo Gaming. Sin nada que
/// enseñar no ocupa, tampoco [bottomGap].
class FluxerAchievementLabel extends StatelessWidget {
  const FluxerAchievementLabel({super.key, this.owner, this.fontSize = 12, this.bottomGap = 0, this.onLight = false, this.showBadge = true});

  /// «servidor:usuario»; sin él, el usuario activo.
  final String? owner;
  final double fontSize;
  final double bottomGap;
  final bool onLight;
  final bool showBadge;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([GetIt.instance<UserPreferences>(), FluxerRewards.equipped]),
        builder: (context, _) {
          final worn = FluxerGaming.enabled ? FluxerRewards.equipped.value[owner ?? FluxerHubClient.activeOwner] : null;
          if (worn == null || (worn.title == null && (!showBadge || worn.badge == null))) return const SizedBox.shrink();
          return Padding(padding: EdgeInsets.only(bottom: bottomGap), child: _label(worn));
        },
      );

  Widget _label(FluxerEquipped worn) {
    final gold = onLight ? const Color(0xFF8A6100) : const Color(0xFFFFC83C);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        if (worn.title case final title?) ...[
          Icon(Symbols.crown_rounded, size: fontSize + 4, color: gold, fill: 1),
          Flexible(
            child: FluxerScrollingText(title, style: TextStyle(color: gold, fontSize: fontSize, fontWeight: FontWeight.w600)),
          ),
        ],
        if (showBadge) FluxerWornBadge(owner: owner, size: fontSize * 2.6),
      ],
    );
  }
}

/// La medalla que lleva puesta, en modo Gaming. Sin ella no ocupa, tampoco [startGap].
class FluxerWornBadge extends StatelessWidget {
  const FluxerWornBadge({super.key, this.owner, required this.size, this.startGap = 0});

  /// «servidor:usuario»; sin él, el usuario activo.
  final String? owner;
  final double size;
  final double startGap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([GetIt.instance<UserPreferences>(), FluxerRewards.equipped]),
        builder: (context, _) {
          final badge = FluxerGaming.enabled ? FluxerRewards.equipped.value[owner ?? FluxerHubClient.activeOwner]?.badge : null;
          if (badge == null) return const SizedBox.shrink();
          final trophy = Icon(Icons.emoji_events_rounded, size: size * 0.8, color: fluxerRarityColor(badge.rarity));
          return Padding(
            padding: EdgeInsets.only(left: startGap),
            child: Tooltip(
              message: badge.name,
              child: SizedBox.square(
                dimension: size,
                child: badge.imageUrl == null ? Center(child: trophy) : FluxerAchievementImage(badge.imageUrl!, fallback: trophy),
              ),
            ),
          );
        },
      );
}

/// Una línea que, si no cabe, se desplaza sola hasta enseñarse entera y vuelve a empezar.
class FluxerScrollingText extends StatelessWidget {
  const FluxerScrollingText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => MarqueeText(
        text: text,
        // Con la letra de alrededor: es la que se mide para saber si cabe.
        style: DefaultTextStyle.of(context).style.merge(style),
        millisPerPixel: 35,
        gap: 28,
        showDotSeparator: false,
      );
}

/// La etiqueta morada de un grupo del cliente.
class FluxerGroupBadge extends StatelessWidget {
  const FluxerGroupBadge(this.name, {super.key, this.fontSize = 11, this.onLight = false});

  final String name;
  final double fontSize;
  final bool onLight;

  @override
  Widget build(BuildContext context) {
    const purple = Color(0xFFA63DF5);
    return Container(
      padding: EdgeInsets.fromLTRB(5, fontSize - 9, 9, fontSize - 9),
      decoration: BoxDecoration(
        color: onLight ? const Color(0xFF4A1580) : purple.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: purple),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.stars_rounded, size: fontSize + 3, color: const Color(0xFFFFC83C)),
          const SizedBox(width: 5),
          Flexible(
            child: FluxerScrollingText(name, style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
