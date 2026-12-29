import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/supabase/secure_session_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const sessionKey = 'sb-eujlhicairvksvmssruz-auth-token';
  const legacySession = '{"access_token":"tok","refresh_token":"ref"}';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('a chave da sessão é a do projeto', () {
    expect(scapePersistSessionKey(scapeSupabaseUrl), sessionKey);
  });

  test('no aparelho a sessão usa o armazenamento seguro', () async {
    final secure = MemorySessionSecretStore();
    final options = scapeAuthClientOptions(
      web: false,
      secureStore: secure,
      persistSessionKey: sessionKey,
    );

    expect(options.localStorage, isA<SecureSessionLocalStorage>());
    expect(options.pkceAsyncStorage, isA<SecurePkceStorage>());
    final storage = options.localStorage! as SecureSessionLocalStorage;
    expect(storage.usesSecureStore, isTrue);

    await storage.initialize();
    await storage.persistSession(legacySession);

    expect(secure.values[sessionKey], legacySession);
    expect(await storage.accessToken(), legacySession);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(sessionKey), isNull);
  });

  test(
    'migra a sessão antiga uma vez e apaga o armazenamento antigo',
    () async {
      SharedPreferences.setMockInitialValues({sessionKey: legacySession});
      final secure = MemorySessionSecretStore();
      final storage = SecureSessionLocalStorage(
        persistSessionKey: sessionKey,
        secureStore: secure,
      );

      await storage.initialize();

      expect(await storage.hasAccessToken(), isTrue);
      expect(await storage.accessToken(), legacySession);
      expect(secure.values[sessionKey], legacySession);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(sessionKey), isFalse);
      expect(prefs.getString(sessionKey), isNull);
    },
  );

  test('a chave antiga SUPABASE_PERSIST_SESSION_KEY também migra', () async {
    SharedPreferences.setMockInitialValues({
      supabasePersistSessionKey: legacySession,
    });
    final secure = MemorySessionSecretStore();
    final storage = SecureSessionLocalStorage(
      persistSessionKey: sessionKey,
      secureStore: secure,
    );

    await storage.initialize();

    expect(secure.values[sessionKey], legacySession);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(supabasePersistSessionKey), isFalse);
  });

  test('não sobrescreve sessão que já está no cofre', () async {
    SharedPreferences.setMockInitialValues({sessionKey: 'sessao-antiga'});
    final secure = MemorySessionSecretStore({sessionKey: 'sessao-atual'});
    final storage = SecureSessionLocalStorage(
      persistSessionKey: sessionKey,
      secureStore: secure,
    );

    await storage.initialize();

    expect(await storage.accessToken(), 'sessao-atual');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(sessionKey), isFalse);
  });

  test('sem sessão antiga o cofre continua vazio', () async {
    final secure = MemorySessionSecretStore();
    final storage = SecureSessionLocalStorage(
      persistSessionKey: sessionKey,
      secureStore: secure,
    );

    await storage.initialize();

    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
    expect(secure.values, isEmpty);
  });

  test('sair apaga o cofre e qualquer resto no armazenamento antigo', () async {
    SharedPreferences.setMockInitialValues({sessionKey: legacySession});
    final secure = MemorySessionSecretStore();
    final storage = SecureSessionLocalStorage(
      persistSessionKey: sessionKey,
      secureStore: secure,
    );
    await storage.initialize();
    await storage.removePersistedSession();

    expect(await storage.accessToken(), isNull);
    expect(secure.values.containsKey(sessionKey), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(sessionKey), isFalse);
  });

  test('o verificador PKCE antigo sai de SharedPreferences', () async {
    const pkceKey = 'supabase.auth.token-code-verifier';
    SharedPreferences.setMockInitialValues({pkceKey: 'verifier'});
    final secure = MemorySessionSecretStore();
    final pkce = SecurePkceStorage(secureStore: secure);

    expect(await pkce.getItem(key: pkceKey), 'verifier');
    expect(secure.values[pkceKey], 'verifier');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(pkceKey), isFalse);
  });

  test('na web permanece o armazenamento padrão', () {
    final options = scapeAuthClientOptions(web: true);
    expect(options.localStorage, isNull);
    expect(options.pkceAsyncStorage, isNull);
  });

  test('o cofre real grava e lê pelo flutter_secure_storage', () async {
    final store = FlutterSecureSessionStore();
    await store.write(sessionKey, legacySession);
    expect(await store.read(sessionKey), legacySession);
    await store.delete(sessionKey);
    expect(await store.read(sessionKey), isNull);
  });
}
