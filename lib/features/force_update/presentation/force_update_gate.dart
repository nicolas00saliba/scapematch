import 'dart:async';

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
    this.fetchTimeout = const Duration(seconds: 5),
  });

  final Widget child;
  final MinVersionRepository? repository;
  final String? installedVersion;
  final TargetPlatform? platform;
  final bool? web;
  final AppMode? mode;
  final bool? supabaseReady;
  final Duration fetchTimeout;

  @override
  State<ForceUpdateGate> createState() => _ForceUpdateGateState();
}

class _ForceUpdateGateState extends State<ForceUpdateGate>
    with WidgetsBindingObserver {
  MinVersionDecision _decision = const MinVersionDecision.allow();
  bool _ready = false;
  bool _evaluating = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _evaluate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _evaluate();
    }
  }

  Future<void> _evaluate() async {
    if (_evaluating) return;
    _evaluating = true;
    final generation = ++_generation;
    try {
      final applies = minVersionApplies(
        web: widget.web ?? kIsWeb,
        mode: widget.mode ?? kAppMode,
        supabaseReady: widget.supabaseReady ?? scapeSupabaseReady,
      );
      if (!applies) {
        if (mounted && generation == _generation) {
          setState(() => _ready = true);
        }
        return;
      }

      final platform = nativeStorePlatform(
        widget.platform ?? defaultTargetPlatform,
      );
      final installed =
          widget.installedVersion ?? (await PackageInfo.fromPlatform()).version;
      final repository = widget.repository ?? MinVersionRepository();

      MinVersionConfig? cached;
      try {
        cached = await repository.readCache(platform);
      } on Object {
        cached = null;
      }
      if (!mounted || generation != _generation) return;

      final cachedDecision = decideMinVersion(
        applies: true,
        installedVersion: installed,
        fresh: null,
        cached: cached,
        fetchFailed: true,
      );
      if (cachedDecision.blocked) {
        setState(() {
          _decision = cachedDecision;
          _ready = true;
        });
      }

      MinVersionConfig? fresh;
      var fetchFailed = false;
      try {
        fresh = await repository.fetch(platform).timeout(widget.fetchTimeout);
      } on Object {
        fetchFailed = true;
      }
      if (!mounted || generation != _generation) return;

      final decision = decideMinVersion(
        applies: true,
        installedVersion: installed,
        fresh: fetchFailed ? null : fresh,
        cached: cached,
        fetchFailed: fetchFailed,
      );
      // Reavaliação não libera um app que já estava bloqueado se a rede falhou.
      if (_decision.blocked && !decision.blocked && fetchFailed) {
        return;
      }
      setState(() {
        _decision = decision;
        _ready = true;
      });
    } finally {
      if (generation == _generation) {
        _evaluating = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_decision.blocked) {
      return ForceUpdateScreen(
        minVersion: _decision.minVersion ?? '',
        storeUrl: _decision.storeUrl,
      );
    }
    if (!_ready) return widget.child;
    return widget.child;
  }
}
