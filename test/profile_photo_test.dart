import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/core/ui/person_avatar.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/core/imaging/avatar_url.dart';
import 'package:scapematch/features/account/data/profile_photo_bytes.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/account/data/profile_photo_service.dart';
import 'package:scapematch/features/account/presentation/account_photo_header.dart';
import 'package:scapematch/features/account/presentation/account_screen.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';

void main() {
  test('a tiny png becomes a jpeg 512 under the limit', () async {
    final png = Uint8List.fromList(
      img.encodePng(img.Image(width: 8, height: 8)),
    );
    final jpeg = await prepareProfilePhoto(
      png,
      detectFaces: (_) async => const [],
    );
    expect(jpeg.length, lessThan(profilePhotoTargetBytes));
    expect(jpeg[0], 0xFF);
    expect(jpeg[1], 0xD8);
    final decoded = img.decodeJpg(jpeg);
    expect(decoded, isNotNull);
    expect(decoded!.width, 512);
    expect(decoded.height, 512);
  });

  test('text is not a profile photo', () async {
    await expectLater(
      prepareProfilePhoto(Uint8List.fromList('não é foto'.codeUnits)),
      throwsA(
        isA<ProfilePhotoException>().having(
          (error) => error.message,
          'message',
          contains('abrir'),
        ),
      ),
    );
  });

  test('the public url is only the project host', () {
    const userId = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
    final url = profileAvatarUrl(userId: userId, version: 7);
    expect(
      url,
      'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/$userId/avatar.jpg?v=7',
    );
    expect(trustedAvatarUrl(url), url);
    expect(
      trustedAvatarUrl(
        'https://servidor-dela.com/storage/v1/object/public/avatars/$userId/avatar.jpg?v=7',
      ),
      isNull,
    );
  });

  testWidgets('no photo and a failed photo both show the white person', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: const Scaffold(
          body: Column(
            children: [
              UserAvatar(name: 'Nícolas'),
              UserAvatar(
                name: 'João Vitor',
                imageUrl:
                    'https://servidor-dela.com/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg?v=1',
              ),
              ScapePhoto(asset: 'assets/images/news/terror.jpg'),
            ],
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
    expect(find.byType(MediaPlaceholder), findsWidgets);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is MediaPlaceholder &&
            widget.kind == MediaPlaceholderKind.person,
      ),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            ((widget.image as AssetImage).assetName.contains('/people/') ||
                (widget.image as AssetImage).assetName.contains('/news/') ||
                (widget.image as AssetImage).assetName.contains('/rooms/')),
      ),
      findsNothing,
    );
  });

  testWidgets('a valid photo url is the image', (tester) async {
    const url =
        'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg?v=1';
    await tester.pumpWidget(
      const MaterialApp(home: UserAvatar(name: 'Nícolas', imageUrl: url)),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<NetworkImage>());
    expect((image.image as NetworkImage).url, url);
    expect(image.fit, BoxFit.cover);
  });

  testWidgets('the signed-in account offers add and does not use a stock face', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    await tester.tap(find.byKey(AppKeys.accountTab));
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(find.text('Adicionar foto'), findsOneWidget);
    expect(find.byKey(AppKeys.accountAvatar), findsOneWidget);
    expect(find.byType(AccountPhotoHeader), findsOneWidget);
    expect(find.text('Remover foto'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AccountPhotoHeader),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is MediaPlaceholder &&
              widget.kind == MediaPlaceholderKind.person,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('changing and removing the photo go through the service', (
    tester,
  ) async {
    final service = _RecordingPhoto();
    final auth = FakeAuthRepository(
      signedIn: sampleCurrentUser.copyWith(
        avatarUrl:
            'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg?v=1',
      ),
    );
    await pumpScapeMatch(
      tester,
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profilePhotoServiceProvider.overrideWithValue(service),
      ],
    );
    await tester.tap(find.byKey(AppKeys.accountTab));
    await tester.pumpAndSettle();
    expect(find.text('Alterar foto'), findsOneWidget);
    expect(find.text('Remover foto'), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.accountPhotoAdd));
    await tester.pumpAndSettle();
    expect(service.replacements, 1);
    await tester.tap(find.byKey(AppKeys.accountPhotoRemove));
    await tester.pumpAndSettle();
    expect(service.removals, 1);
  });
}

class _RecordingPhoto implements ProfilePhotoService {
  var replacements = 0;
  var removals = 0;

  @override
  Future<String?> replace() async {
    replacements += 1;
    return null;
  }

  @override
  Future<String?> remove() async {
    removals += 1;
    return null;
  }
}
