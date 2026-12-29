import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Chave padrão do `supabase_flutter` 2.18.3 para este projeto.
String scapePersistSessionKey(String url) {
  return 'sb-${Uri.parse(url).host.split('.').first}-auth-token';
}

/// Prefixo do verificador PKCE no gotrue 2.27.3.
const scapePkceStoragePrefix = 'supabase.auth.token';

/// Cofre da sessão: Keystore no Android, Keychain neste aparelho no iOS.
abstract class SessionSecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Implementação real. `first_unlock_this_device` impede iCloud e backup
/// de levar o item para outro aparelho. No Android a chave fica no Keystore.
class FlutterSecureSessionStore implements SessionSecretStore {
  FlutterSecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? scapeSecureStorage;

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) {
    return _storage.write(key: key, value: value);
  }

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Opções fixas do cofre. Sem sincronização e só neste aparelho.
const scapeSecureStorage = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
    synchronizable: false,
  ),
  aOptions: AndroidOptions(),
);

/// Cofre em memória para os testes unitários.
class MemorySessionSecretStore implements SessionSecretStore {
  MemorySessionSecretStore([Map<String, String>? seed]) : values = {...?seed};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

/// Sessão do Supabase no armazenamento seguro, com migração única
/// a partir de SharedPreferences / UserDefaults.
class SecureSessionLocalStorage extends LocalStorage {
  SecureSessionLocalStorage({
    required this.persistSessionKey,
    SessionSecretStore? secureStore,
    Future<SharedPreferences> Function()? preferences,
  }) : _secure = secureStore ?? FlutterSecureSessionStore(),
       _preferences = preferences ?? SharedPreferences.getInstance;

  final String persistSessionKey;
  final SessionSecretStore _secure;
  final Future<SharedPreferences> Function() _preferences;

  /// Verdadeiro depois que [initialize] usou o cofre seguro.
  bool get usesSecureStore => true;

  @override
  Future<void> initialize() async {
    await _migrateLegacySession();
  }

  @override
  Future<bool> hasAccessToken() async {
    final value = await accessToken();
    return value != null && value.isNotEmpty;
  }

  @override
  Future<String?> accessToken() => _secure.read(persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) {
    return _secure.write(persistSessionKey, persistSessionString);
  }

  @override
  Future<void> removePersistedSession() async {
    await _secure.delete(persistSessionKey);
    final prefs = await _preferences();
    await prefs.remove(persistSessionKey);
    await prefs.remove(supabasePersistSessionKey);
  }

  Future<void> _migrateLegacySession() async {
    final prefs = await _preferences();
    final current = await _secure.read(persistSessionKey);
    final legacy =
        prefs.getString(persistSessionKey) ??
        prefs.getString(supabasePersistSessionKey);

    if ((current == null || current.isEmpty) &&
        legacy != null &&
        legacy.isNotEmpty) {
      await _secure.write(persistSessionKey, legacy);
    }

    if (prefs.containsKey(persistSessionKey)) {
      await prefs.remove(persistSessionKey);
    }
    if (prefs.containsKey(supabasePersistSessionKey)) {
      await prefs.remove(supabasePersistSessionKey);
    }
  }
}

/// Verificador PKCE no mesmo cofre. Sem isso o código continuaria
/// em SharedPreferences depois da troca da sessão.
class SecurePkceStorage extends GotrueAsyncStorage {
  SecurePkceStorage({
    SessionSecretStore? secureStore,
    Future<SharedPreferences> Function()? preferences,
  }) : _secure = secureStore ?? FlutterSecureSessionStore(),
       _preferences = preferences ?? SharedPreferences.getInstance;

  final SessionSecretStore _secure;
  final Future<SharedPreferences> Function() _preferences;

  @override
  Future<String?> getItem({required String key}) async {
    await _migrateIfNeeded(key);
    return _secure.read(key);
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    await _secure.write(key, value);
    final prefs = await _preferences();
    if (prefs.containsKey(key)) {
      await prefs.remove(key);
    }
  }

  @override
  Future<void> removeItem({required String key}) async {
    await _secure.delete(key);
    final prefs = await _preferences();
    await prefs.remove(key);
  }

  Future<void> _migrateIfNeeded(String key) async {
    final current = await _secure.read(key);
    if (current != null && current.isNotEmpty) {
      final prefs = await _preferences();
      if (prefs.containsKey(key)) await prefs.remove(key);
      return;
    }
    final prefs = await _preferences();
    final legacy = prefs.getString(key);
    if (legacy == null || legacy.isEmpty) return;
    await _secure.write(key, legacy);
    await prefs.remove(key);
  }
}

/// Opções de autenticação deste binário.
///
/// Na web o `supabase_flutter` continua no armazenamento padrão
/// (`window.localStorage`). No Android e no iOS a sessão vai para o cofre.
FlutterAuthClientOptions scapeAuthClientOptions({
  bool? web,
  SessionSecretStore? secureStore,
  Future<SharedPreferences> Function()? preferences,
  String? persistSessionKey,
}) {
  final onWeb = web ?? kIsWeb;
  if (onWeb) {
    return const FlutterAuthClientOptions();
  }
  final key =
      persistSessionKey ??
      scapePersistSessionKey('https://eujlhicairvksvmssruz.supabase.co');
  return FlutterAuthClientOptions(
    localStorage: SecureSessionLocalStorage(
      persistSessionKey: key,
      secureStore: secureStore,
      preferences: preferences,
    ),
    pkceAsyncStorage: SecurePkceStorage(
      secureStore: secureStore,
      preferences: preferences,
    ),
  );
}
