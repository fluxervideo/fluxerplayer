// Avatares de «ver en grupo»: del Hub, solo del grupo en el que se está.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/fluxer/hub/fluxer_group_avatars.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/syncplay/syncplay_manager.dart';
import 'package:playback_core/playback_core.dart';

class _MockPlaybackManager extends Mock implements PlaybackManager {}

class _MockUserPreferences extends Mock implements UserPreferences {}

void main() {
  late List<(String, List<String>)> asked;
  late Map<String, String?>? answer;
  late int changes;
  late FluxerGroupAvatars avatars;

  setUp(() {
    asked = [];
    answer = {'Ana': 'http://hub/a.png'};
    changes = 0;
    avatars = FluxerGroupAvatars(() => changes++, ask: (group, names) async {
      asked.add((group, names));
      return answer;
    });
  });

  String? url(String name, {String? group = 'g1', List<String> people = const ['Ana', 'Luis']}) =>
      avatars.urlFor(name, groupId: group, participants: people);

  testWidgets('pregunta una vez por cambio y vuelve a mirar por quien falta', (tester) async {
    expect(url('Ana'), isNull);
    url('Luis', people: const ['Luis', 'Ana']);
    await tester.pump();
    expect(asked, hasLength(1));
    expect(asked.single.$1, 'g1');
    expect(changes, 1);
    expect(url('ana '), 'http://hub/a.png');
    expect(url('Luis'), isNull);

    answer = {'Ana': 'http://hub/a.png', 'Luis': null};
    await tester.pump(const Duration(seconds: 10));
    expect(asked, hasLength(2));
    await tester.pump(const Duration(minutes: 5));
    expect(asked, hasLength(2));
  });

  testWidgets('sin grupo, o por quien no está en él, no pregunta', (tester) async {
    expect(url('Ana', group: null), isNull);
    expect(url('Ana', people: const []), isNull);
    expect(asked, isEmpty);

    url('Ana');
    await tester.pump();
    expect(url('Otra persona'), isNull);
    expect(asked, hasLength(1));
    avatars.reset();
  });

  testWidgets('sin conexión quedan las iniciales, con dos intentos más', (tester) async {
    answer = null;
    url('Ana');
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(minutes: 5));
    expect(asked, hasLength(3));
    expect(url('Ana'), isNull);
  });

  testWidgets('lo que llega tras cambiar de sesión no cuenta', (tester) async {
    final gate = Completer<Map<String, String?>?>();
    final late = FluxerGroupAvatars(() => changes++, ask: (_, _) => gate.future);
    late.urlFor('Ana', groupId: 'g1', participants: const ['Ana']);
    late.reset();
    gate.complete({'Ana': 'http://hub/a.png'});
    await tester.pump();
    expect(changes, 0);
  });

  testWidgets('la pantalla usa el grupo en el que se está', (tester) async {
    final manager = SyncPlayManager(_MockPlaybackManager(), _MockUserPreferences())..groupAvatars = avatars;
    expect(manager.participantImageUrlFor('Ana'), isNull);
    expect(asked, isEmpty);
    manager.state
      ..enabled = true
      ..groupId = 'g1'
      ..participants = const ['Ana'];
    manager.participantImageUrlFor('Ana');
    await tester.pump();
    expect(manager.participantImageUrlFor('Ana'), 'http://hub/a.png');
    manager.leaveForSessionChange(notifyServer: false);
    expect(manager.participantImageUrlFor('Ana'), isNull);
  });
}
