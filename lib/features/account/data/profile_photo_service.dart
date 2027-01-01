import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/imaging/avatar_url.dart';
import 'package:scapematch/features/account/data/profile_photo_bytes.dart';
import 'package:scapematch/features/auth/domain/auth_repository.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Troca ou remove a foto da conta. Nulo quando deu certo ou a pessoa cancelou.
abstract class ProfilePhotoService {
  Future<String?> replace();

  Future<String?> remove();
}

/// Conta de exemplo: o boneco fica, a foto não sobe.
class DisabledProfilePhotoService implements ProfilePhotoService {
  const DisabledProfilePhotoService();

  static const message =
      'A foto entra na conta do EscapeMatch, quando o login é o de verdade.';

  @override
  Future<String?> replace() async => message;

  @override
  Future<String?> remove() async => message;
}

class SupabaseProfilePhotoService implements ProfilePhotoService {
  SupabaseProfilePhotoService({
    required this.client,
    required this.auth,
    required this.userId,
    this.pickBytes,
  });

  final SupabaseClient client;
  final AuthRepository auth;
  final String userId;

  /// Os testes trocam o seletor. Nulo usa o seletor do aparelho.
  final Future<Uint8List?> Function()? pickBytes;

  static const bucket = 'avatars';

  static const _legacyName = 'avatar.jpg';

  @override
  Future<String?> replace() async {
    if (userId.isEmpty) return 'Entre na conta para trocar a foto.';
    try {
      final raw = await (pickBytes ?? _pick)();
      if (raw == null) return null;
      final jpeg = await prepareProfilePhoto(raw);
      final name = randomAvatarObjectName();
      await client.storage
          .from(bucket)
          .uploadBinary(
            '$userId/$name',
            jpeg,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              cacheControl: '3600',
            ),
          );
      final failure = await auth.saveAvatarUrl(
        profileAvatarUrl(userId: userId, objectName: name),
      );
      if (failure == null) {
        await _removeOthers(keep: name);
      }
      return failure;
    } on ProfilePhotoException catch (error) {
      return error.message;
    } on Object {
      return 'Não foi possível enviar a foto. Confira a conexão e tente de novo.';
    }
  }

  @override
  Future<String?> remove() async {
    if (userId.isEmpty) return 'Entre na conta para tirar a foto.';
    try {
      await _removeOthers();
    } on Object {
      // O arquivo pode já não estar lá. A conta volta ao boneco mesmo assim.
    }
    return auth.saveAvatarUrl(null);
  }

  /// Apaga as fotos antigas da própria pasta, inclusive o legado
  /// `avatar.jpg`. Falha aqui não desfaz a troca.
  Future<void> _removeOthers({String? keep}) async {
    final storage = client.storage.from(bucket);
    final names = <String>{_legacyName};
    try {
      for (final file in await storage.list(path: userId)) {
        names.add(file.name);
      }
    } on Object {
      // Sem a lista, tenta ao menos o nome legado.
    }
    names.remove(keep);
    if (names.isEmpty) return;
    try {
      await storage.remove([for (final name in names) '$userId/$name']);
    } on Object {
      // O arquivo pode já não estar lá.
    }
  }

  Future<Uint8List?> _pick() async {
    final picked = await FilePicker.pickFiles(type: FileType.image);
    if (picked.isEmpty) return null;
    final bytes = await picked.single.readAsBytes();
    if (bytes.isEmpty) {
      throw const ProfilePhotoException(
        'Não consegui ler esta foto. Tente outra.',
      );
    }
    return bytes;
  }
}

final profilePhotoServiceProvider = Provider<ProfilePhotoService>((ref) {
  if (!ref.watch(backendPlanProvider).connectsSupabase) {
    return const DisabledProfilePhotoService();
  }
  return SupabaseProfilePhotoService(
    client: ref.watch(supabaseClientProvider),
    auth: ref.watch(authRepositoryProvider),
    userId: ref.watch(authSessionProvider.select((user) => user?.id)) ?? '',
  );
});
