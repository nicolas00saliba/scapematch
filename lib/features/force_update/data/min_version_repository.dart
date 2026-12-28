import 'dart:convert';

import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/force_update/domain/min_version_policy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const minVersionCacheKey = 'escapematch.min_version_cache';

/// Lê a versão mínima pública e guarda a última resposta boa.
class MinVersionRepository {
  MinVersionRepository({
    this._client,
    Future<SharedPreferences> Function()? preferences,
  }) : _preferences = preferences ?? SharedPreferences.getInstance;

  final SupabaseClient? _client;
  final Future<SharedPreferences> Function() _preferences;

  Future<MinVersionConfig?> fetch(String platform) async {
    final client = _client ?? (scapeSupabaseReady ? scapeSupabase : null);
    if (client == null) {
      throw StateError('backend indisponível');
    }
    final row = await client
        .from('app_min_versions')
        .select('platform, min_version, store_url')
        .eq('platform', platform)
        .maybeSingle();
    if (row == null) return null;
    final config = MinVersionConfig(
      platform: row['platform'] as String,
      minVersion: row['min_version'] as String,
      storeUrl: row['store_url'] as String?,
    );
    await cacheFetchedConfig(config);
    return config;
  }

  /// Grava o cache sem descartar a configuração se o disco falhar.
  Future<MinVersionConfig> cacheFetchedConfig(MinVersionConfig config) async {
    try {
      await _writeCache(config);
    } on Object {
      // A resposta do servidor continua válida.
    }
    return config;
  }

  Future<MinVersionConfig?> readCache(String platform) async {
    try {
      final prefs = await _preferences();
      final raw = prefs.getString('$minVersionCacheKey.$platform');
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return MinVersionConfig(
        platform: map['platform'] as String? ?? platform,
        minVersion: map['min_version'] as String? ?? '',
        storeUrl: map['store_url'] as String?,
      );
    } on Object {
      return null;
    }
  }

  Future<void> _writeCache(MinVersionConfig config) async {
    final prefs = await _preferences();
    await prefs.setString(
      '$minVersionCacheKey.${config.platform}',
      jsonEncode({
        'platform': config.platform,
        'min_version': config.minVersion,
        'store_url': config.storeUrl,
      }),
    );
  }
}
