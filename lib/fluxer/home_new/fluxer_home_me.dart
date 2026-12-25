// FluxerPlayer: en la fila de avatar y logros, quién es y lo que lleva puesto:
// su avatar, su medalla, su título y su grupo.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../../auth/repositories/user_repository.dart';
import '../gaming/fluxer_gaming.dart';
import '../hub/fluxer_hub_client.dart';
import '../widgets/fluxer_sidebar_user_tags.dart';
import 'fluxer_new_home_bar.dart';

class FluxerHomeMe extends StatefulWidget {
  const FluxerHomeMe({super.key, required this.height});

  final double height;

  @override
  State<FluxerHomeMe> createState() => _FluxerHomeMeState();
}

class _FluxerHomeMeState extends State<FluxerHomeMe> {
  @override
  void initState() {
    super.initState();
    // Lo que lleva puesto llega con sus datos del Hub; si ahora no contesta,
    // sale en la siguiente vuelta.
    unawaited(FluxerHubClient.instance.me().then((_) {}, onError: (_) {}));
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final getIt = GetIt.instance;
    final repo = getIt.isRegistered<UserRepository>() ? getIt<UserRepository>() : null;
    final avatar = h * 0.62;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: h * 0.16),
      child: Row(
        spacing: h * 0.14,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              FluxerHomeAvatar(size: avatar),
              Positioned(right: -h * 0.06, bottom: -h * 0.06, child: FluxerWornBadge(size: h * 0.3)),
            ],
          ),
          Expanded(
            child: StreamBuilder(
              stream: repo?.currentUserStream,
              builder: (context, _) => ValueListenableBuilder(
                valueListenable: FluxerHubClient.groups,
                builder: (context, _, _) {
                  final group = FluxerHubClient.groupOf(FluxerHubClient.activeOwner);
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: h * 0.03,
                    children: [
                      Text(
                        repo?.currentUser?.name ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: h * 0.2, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                      if (FluxerGaming.enabled) FluxerAchievementLabel(fontSize: h * 0.13, showBadge: false),
                      if (group != null) FluxerGroupBadge(group, fontSize: (h * 0.105).clamp(9.5, 16)),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
