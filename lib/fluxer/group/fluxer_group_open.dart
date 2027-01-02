// FluxerPlayer: «Ver en grupo» desde la ficha de un título.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/aggregated_item.dart';
import 'fluxer_group.dart';
import 'fluxer_group_new_screen.dart';
import 'fluxer_group_room_screen.dart';
import 'fluxer_group_widgets.dart';

/// Sin sala, crea una con él; el anfitrión de una lo pone en la suya. De una
/// serie, el episodio que toca.
Future<void> openFluxerGroupFor(BuildContext context, AggregatedItem item) async {
  final room = FluxerGroup.room;
  if (room == null) {
    await context.push(FluxerGroupNewScreen.routeFor(item));
    return;
  }
  if (room.isHost) {
    try {
      final playable = await FluxerGroup.playable(item);
      if (playable == null) throw const GroupError('no_episode');
      await FluxerGroup.choose(playable);
    } catch (e) {
      if (context.mounted) groupFailed(context, e);
      return;
    }
  }
  if (context.mounted) await context.push(FluxerGroupRoomScreen.route);
}
