import 'package:flutter/foundation.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/features/force_update/domain/app_version.dart';

/// Configuração pública de uma plataforma.
class MinVersionConfig {
  const MinVersionConfig({
    required this.platform,
    required this.minVersion,
    this.storeUrl,
  });

  final String platform;
  final String minVersion;
  final String? storeUrl;
}

/// Resultado da trava. A web nunca bloqueia.
class MinVersionDecision {
  const MinVersionDecision.allow()
    : blocked = false,
      storeUrl = null,
      minVersion = null;

  const MinVersionDecision.block({required this.minVersion, this.storeUrl})
    : blocked = true;

  final bool blocked;
  final String? minVersion;
  final String? storeUrl;
}

/// A trava vale só no app nativo real, depois do cliente pronto.
bool minVersionApplies({
  required bool web,
  required AppMode mode,
  required bool supabaseReady,
}) {
  return !web && mode == AppMode.real && supabaseReady;
}

String nativeStorePlatform(TargetPlatform platform) {
  return platform == TargetPlatform.iOS ? 'ios' : 'android';
}

/// Sem conexão:
/// - se já houve uma leitura boa, vale o último mínimo gravado;
/// - se nunca leu, o app segue (não trava a primeira abertura nem uma
///   queda do backend).
/// Configuração inválida conta como falha de leitura.
MinVersionDecision decideMinVersion({
  required bool applies,
  required String installedVersion,
  MinVersionConfig? fresh,
  MinVersionConfig? cached,
  required bool fetchFailed,
}) {
  if (!applies) return const MinVersionDecision.allow();

  final config = fresh ?? (fetchFailed ? cached : null);
  if (config == null) return const MinVersionDecision.allow();
  if (config.minVersion.trim().isEmpty) {
    return const MinVersionDecision.allow();
  }
  if (!isBelowMinimumVersion(installedVersion, config.minVersion)) {
    return const MinVersionDecision.allow();
  }
  return MinVersionDecision.block(
    minVersion: config.minVersion,
    storeUrl: config.storeUrl,
  );
}
