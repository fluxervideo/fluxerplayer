import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin/auth/models/user.dart';
import 'package:moonfin/auth/store/authentication_store.dart';
import 'package:moonfin/di/modules/auth_module.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => GetIt.instance.reset());

  test('la sesión se queda donde siempre, no en el almacén seguro', () async {
    SharedPreferences.setMockInitialValues({});
    registerAuthModule();
    final store = GetIt.instance<AuthenticationStore>();
    await store.init();
    await store.putUser(PrivateUser(id: 'u', name: 'u', serverId: 's', accessToken: 'tok-u', lastUsed: DateTime.utc(2026)));
    final saved = (await SharedPreferences.getInstance()).getString('authentication_store_json');
    expect(saved, contains('tok-u'));
  });
}
