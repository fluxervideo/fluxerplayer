// FluxerPlayer: bajo el nombre del usuario en la barra lateral, el logro y el
// primer grupo del cliente en el Hub.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../preference/user_preferences.dart';
import '../achievements/fluxer_achievements.dart';
import '../fluxer_strings.dart';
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

/// El logro del usuario, con su corona dorada. De momento, un texto fijo. Con
/// los logros desactivados no ocupa nada, tampoco [bottomGap].
class FluxerAchievementLabel extends StatelessWidget {
  const FluxerAchievementLabel({super.key, this.fontSize = 12, this.bottomGap = 0, this.onLight = false});

  final double fontSize;
  final double bottomGap;
  final bool onLight;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GetIt.instance<UserPreferences>(),
      builder: (context, _) => FluxerAchievements.enabled
          ? Padding(padding: EdgeInsets.only(bottom: bottomGap), child: _label(context))
          : const SizedBox.shrink(),
    );
  }

  Widget _label(BuildContext context) {
    final gold = onLight ? const Color(0xFF8A6100) : const Color(0xFFFFC83C);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Symbols.crown_rounded, size: fontSize + 4, color: gold, fill: 1),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            FluxerStrings.of(context).firstSession,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: gold, fontSize: fontSize, fontWeight: FontWeight.w600),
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
