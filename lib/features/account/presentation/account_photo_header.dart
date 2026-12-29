import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/imaging/avatar_url.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/person_avatar.dart';
import 'package:scapematch/features/account/data/profile_photo_service.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/features/groups/presentation/group_detail_view_model.dart';
import 'package:scapematch/features/groups/presentation/my_groups_view_model.dart';

/// Foto da pessoa logada, com adicionar, trocar e remover.
class AccountPhotoHeader extends ConsumerStatefulWidget {
  const AccountPhotoHeader({super.key, required this.user});

  final CurrentUser user;

  @override
  ConsumerState<AccountPhotoHeader> createState() => _AccountPhotoHeaderState();
}

class _AccountPhotoHeaderState extends ConsumerState<AccountPhotoHeader> {
  var _busy = false;

  bool get _hasPhoto {
    return trustedAvatarUrl(widget.user.avatarUrl) != null;
  }

  bool get _profileReady {
    return ref.read(authRepositoryProvider).profileConfirmed;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authSessionProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pending = !_hasPhoto && !_profileReady;
    final title = _hasPhoto
        ? 'Sua foto no EscapeMatch'
        : pending
        ? 'Carregando foto'
        : 'Sem foto ainda';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            UserAvatar(
              key: AppKeys.accountAvatar,
              name: widget.user.displayName,
              radius: 36,
              imageUrl: widget.user.avatarUrl,
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Material(
                color: const Color(0xFFF08A4B),
                shape: const CircleBorder(),
                child: InkWell(
                  key: AppKeys.accountPhotoAdd,
                  customBorder: const CircleBorder(),
                  onTap: _busy ? null : _replace,
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.photo_camera_outlined,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (pending)
                    const SizedBox(
                      height: 48,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(Icons.hourglass_empty, size: 18),
                      ),
                    )
                  else ...[
                    TextButton(
                      onPressed: _busy ? null : _replace,
                      child: Text(
                        _hasPhoto ? 'Alterar foto' : 'Adicionar foto',
                      ),
                    ),
                    if (_hasPhoto)
                      TextButton(
                        key: AppKeys.accountPhotoRemove,
                        onPressed: _busy ? null : _remove,
                        child: Text(
                          'Remover foto',
                          style: TextStyle(color: scheme.error),
                        ),
                      ),
                    if (_busy)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _replace() => _run(() {
    return ref.read(profilePhotoServiceProvider).replace();
  });

  Future<void> _remove() => _run(() {
    return ref.read(profilePhotoServiceProvider).remove();
  });

  Future<void> _run(Future<String?> Function() action) async {
    setState(() => _busy = true);
    final error = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (error == null) {
      await ref.read(authSessionProvider.notifier).reload();
      ref.invalidate(myGroupsViewModelProvider);
      ref.invalidate(findGroupsViewModelProvider);
      ref.invalidate(groupDetailViewModelProvider);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}
