import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/groups/domain/guest_photo.dart';

/// Escolha da foto do convidado. Os testes trocam o provedor.
abstract class GuestPhotoPicker {
  Future<GuestPhoto?> pick();
}

class FileGuestPhotoPicker implements GuestPhotoPicker {
  const FileGuestPhotoPicker();

  @override
  Future<GuestPhoto?> pick() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null) return null;
    return guestPhotoFromBytes(await file.readAsBytes());
  }
}

final guestPhotoPickerProvider = Provider<GuestPhotoPicker>((ref) {
  return const FileGuestPhotoPicker();
});
