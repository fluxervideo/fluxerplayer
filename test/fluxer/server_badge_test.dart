// El servidor de un título: fuera de las tarjetas, y en los detalles con el
// color que tiene en FluxerHub.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/auth/store/authentication_store.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/widgets/fluxer_row_title.dart';
import 'package:moonfin/fluxer/widgets/fluxer_server_badge.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/merged_copy_picker.dart';
import 'package:moonfin/auth/models/server.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Store extends Mock implements AuthenticationStore {}

class _Server extends Mock implements Server {}

Server _server(String id, String name, String address) {
  final server = _Server();
  when(() => server.id).thenReturn(id);
  when(() => server.name).thenReturn(name);
  when(() => server.address).thenReturn(address);
  return server;
}

AggregatedItem _item(String serverId) =>
    AggregatedItem(id: 'a', serverId: serverId, rawData: const {'Name': 'Dune', 'Type': 'Movie'});

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final auth = _Store();
    final servers = [
      _server('id-amber', 'Fluxer Amber', 'https://amber.example/'),
      _server('id-beryl', 'Fluxer Beryl', 'https://beryl.example'),
    ];
    when(auth.getServers).thenReturn(servers);
    GetIt.instance
      ..registerSingleton<UserPreferences>(UserPreferences(store))
      ..registerSingleton<AuthenticationStore>(auth);
    await fluxerSaveServerColors({
      'name': 'Fluxer Amber',
      'color': '#f2a31b',
      'companions': [
        {'name': 'Fluxer Beryl', 'color': '#102030'},
      ],
    });
  });

  tearDown(() => GetIt.instance.reset());

  test('se conoce por el id o por la dirección, y si no, no se inventa', () {
    expect(fluxerServerNameOf(_item('id-beryl')), 'Fluxer Beryl');
    expect(fluxerServerNameOf(_item('https://amber.example')), 'Fluxer Amber');
    expect(fluxerServerNameOf(_item('otro')), isNull);
  });

  testWidgets('sale sin «Fluxer», con el color del Hub', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Center(child: FluxerFileServer(_item('id-beryl')))));
    expect(find.text('Beryl'), findsOneWidget);
    final box = tester.widget<Container>(find.descendant(of: find.byType(FluxerServerBadge), matching: find.byType(Container)));
    expect((box.decoration! as BoxDecoration).color, const Color(0xFF102030));
    expect(tester.widget<Text>(find.text('Beryl')).style!.color, Colors.white);
  });

  testWidgets('en las tarjetas no sale', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }),
    ));
    expect(serverBadge(context, _item('id-beryl'), serverName: 'Fluxer Beryl'), isNull);
  });
}
