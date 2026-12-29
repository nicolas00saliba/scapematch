import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';

/// Relê o perfil ao voltar do segundo plano quando a abertura não confirmou.
class ProfileSessionSync extends ConsumerStatefulWidget {
  const ProfileSessionSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ProfileSessionSync> createState() => _ProfileSessionSyncState();
}

class _ProfileSessionSyncState extends ConsumerState<ProfileSessionSync>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(authSessionProvider.notifier).retryProfileIfNeeded());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
