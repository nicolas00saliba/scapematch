import 'package:scapematch/core/imaging/avatar_url.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Última URL confiável da foto, por id. Nenhum outro dado da conta entra aqui.
class ProfileAvatarStore {
  ProfileAvatarStore();

  static const prefix = 'profile_avatar_url_';

  final Map<String, String> _urls = {};
  var _loaded = false;

  static String keyFor(String userId) => '$prefix$userId';

  String? urlFor(String userId) {
    if (userId.isEmpty) return null;
    return trustedAvatarUrl(_urls[userId]);
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _urls
      ..clear()
      ..addEntries([
        for (final key in prefs.getKeys())
          if (key.startsWith(prefix))
            if (trustedAvatarUrl(prefs.getString(key)) case final url?)
              MapEntry(key.substring(prefix.length), url),
      ]);
    _loaded = true;
  }

  Future<void> remember(String userId, String? raw) async {
    if (!_loaded) await load();
    final url = trustedAvatarUrl(raw);
    if (userId.isEmpty) return;
    if (url == null) {
      await clear(userId);
      return;
    }
    _urls[userId] = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyFor(userId), url);
  }

  Future<void> clear(String userId) async {
    if (userId.isEmpty) return;
    _urls.remove(userId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyFor(userId));
  }
}

final profileAvatarStore = ProfileAvatarStore();
