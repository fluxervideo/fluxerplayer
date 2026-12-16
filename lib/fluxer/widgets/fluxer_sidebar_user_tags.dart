// FluxerPlayer: bajo el nombre del usuario en la barra lateral, lo que
// lleva puesto (modo Gaming) y el primer grupo del cliente en el Hub.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../preference/user_preferences.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../gaming/fluxer_gaming.dart';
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
  // El último grupo de cada usuario: cada pantalla tiene su barra y así no parpadea.
  static final _last = <String?, String?>{};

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

  Future<void> _load() async {
    final userId = widget.userId;
    try {
      final me = await FluxerHubClient.instance.me();
      if (me == null) return;
      final groups = ((me['customer'] as Map?)?['groups'] as List?) ?? const [];
      _last[userId] = groups.whereType<String>().firstOrNull;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final group = _last[widget.userId];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 2),
        FluxerAchievementLabel(onLight: widget.onLight),
        if (group != null) ...[
          const SizedBox(height: 4),
          FluxerGroupBadge(group, onLight: widget.onLight),
        ],
      ],
    );
  }
}

/// El título y los trofeos que lleva puestos, en modo Gaming. Sin nada que
/// enseñar no ocupa, tampoco [bottomGap].
class FluxerAchievementLabel extends StatelessWidget {
  const FluxerAchievementLabel({super.key, this.owner, this.fontSize = 12, this.bottomGap = 0, this.onLight = false});

  /// «servidor:usuario»; sin él, el usuario activo.
  final String? owner;
  final double fontSize;
  final double bottomGap;
  final bool onLight;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([GetIt.instance<UserPreferences>(), FluxerRewards.equipped]),
        builder: (context, _) {
          final worn = FluxerGaming.enabled ? FluxerRewards.equipped.value[owner ?? FluxerHubClient.activeOwner] : null;
          if (worn == null || (worn.title == null && worn.badges.isEmpty)) return const SizedBox.shrink();
          return Padding(padding: EdgeInsets.only(bottom: bottomGap), child: _label(worn));
        },
      );

  Widget _label(FluxerEquipped worn) {
    final gold = onLight ? const Color(0xFF8A6100) : const Color(0xFFFFC83C);
    final size = fontSize + 6;
    Widget trophy(String? rarity) => Icon(Icons.emoji_events_rounded, size: size, color: fluxerRarityColor(rarity));
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        if (worn.title case final title?) ...[
          Icon(Symbols.crown_rounded, size: fontSize + 4, color: gold, fill: 1),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: gold, fontSize: fontSize, fontWeight: FontWeight.w600),
            ),
          ),
        ],
        for (final badge in worn.badges)
          Tooltip(
            message: badge.name,
            child: badge.imageUrl == null
                ? trophy(badge.rarity)
                : SizedBox.square(
                    dimension: size,
                    child: OfflineAwareImage(imageUrl: badge.imageUrl!, fit: BoxFit.contain, errorWidget: (_, _, _) => trophy(badge.rarity)),
                  ),
          ),
      ],
    );
  }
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
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
