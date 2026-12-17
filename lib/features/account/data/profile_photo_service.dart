import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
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

  String get _path => '$userId/avatar.jpg';

  @override
  Future<String?> replace() async {
    if (userId.isEmpty) return 'Entre na conta para trocar a foto.';
    try {
      final raw = await (pickBytes ?? _pick)();
      if (raw == null) return null;
      final jpeg = prepareProfilePhoto(raw);
      await client.storage.from(bucket).uploadBinary(
        _path,
        jpeg,
        fileOptions: const FileOptions(
          upsert: true,
          contentType: 'image/jpeg',
          cacheControl: '3600',
        ),
      );
      final version = DateTime.now().millisecondsSinceEpoch;
      return await auth.saveAvatarUrl(
        profileAvatarUrl(
          supabaseUrl: scapeSupabaseUrl,
          userId: userId,
          version: version,
        ),
      );
    } on ProfilePhotoException catch (error) {
      return error.message;
    } on Object {
      return 'Não foi possível enviar a foto. Tente de novo.';
    }
  }

  @override
  Future<String?> remove() async {
    if (userId.isEmpty) return 'Entre na conta para tirar a foto.';
    try {
      await client.storage.from(bucket).remove([_path]);
    } on Object {
      // O arquivo pode já não estar lá. A conta volta ao boneco mesmo assim.
    }
    return auth.saveAvatarUrl(null);
  }

  Future<Uint8List?> _pick() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      compressionQuality: 85,
    );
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
    userId: ref.watch(authSessionProvider)?.id ?? '',
  );
});
