import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/force_update/data/min_version_repository.dart';
import 'package:scapematch/features/force_update/domain/min_version_policy.dart';
import 'package:scapematch/features/force_update/presentation/force_update_screen.dart';

/// Cobre o app nativo quando a versão instalada ficou abaixo do mínimo.
class ForceUpdateGate extends StatefulWidget {
  const ForceUpdateGate({
    super.key,
    required this.child,
    this.repository,
    this.installedVersion,
    this.platform,
    this.web,
    this.mode,
    this.supabaseReady,
  });

  final Widget child;
  final MinVersionRepository? repository;
  final String? installedVersion;
  final TargetPlatform? platform;
  final bool? web;
  final AppMode? mode;
  final bool? supabaseReady;

  @override
  State<ForceUpdateGate> createState() => _ForceUpdateGateState();
}

class _ForceUpdateGateState extends State<ForceUpdateGate> {
  MinVersionDecision _decision = const MinVersionDecision.allow();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _evaluate();
  }

  Future<void> _evaluate() async {
    final applies = minVersionApplies(
      web: widget.web ?? kIsWeb,
      mode: widget.mode ?? kAppMode,
      supabaseReady: widget.supabaseReady ?? scapeSupabaseReady,
    );
    if (!applies) {
      if (mounted) setState(() => _ready = true);
      return;
    }

    final platform = nativeStorePlatform(
      widget.platform ?? defaultTargetPlatform,
    );
    final installed =
        widget.installedVersion ?? (await PackageInfo.fromPlatform()).version;
    final repository = widget.repository ?? MinVersionRepository();

    MinVersionConfig? fresh;
    var fetchFailed = false;
    try {
      fresh = await repository.fetch(platform);
    } on Object {
      fetchFailed = true;
    }
    final cached = await repository.readCache(platform);
    final decision = decideMinVersion(
      applies: true,
      installedVersion: installed,
      fresh: fresh,
      cached: cached,
      fetchFailed: fetchFailed,
    );
    if (!mounted) return;
    setState(() {
      _decision = decision;
      _ready = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return widget.child;
    if (_decision.blocked) {
      return ForceUpdateScreen(
        minVersion: _decision.minVersion ?? '',
        storeUrl: _decision.storeUrl,
      );
    }
    return widget.child;
  }
}
