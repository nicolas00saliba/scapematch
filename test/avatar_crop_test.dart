import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:scapematch/core/imaging/avatar_crop.dart';
import 'package:scapematch/core/imaging/face_box.dart';
import 'package:scapematch/features/account/data/profile_photo_bytes.dart';

void main() {
  test('rosto no canto superior entra inteiro no quadrado', () {
    const face = FaceBox(left: 8, top: 6, width: 40, height: 48);
    final crop = avatarCropRect(width: 400, height: 300, faces: const [face]);
    expect(crop.containsBox(face), isTrue);
    expect(crop.left, greaterThanOrEqualTo(0));
    expect(crop.top, greaterThanOrEqualTo(0));
    expect(crop.right, lessThanOrEqualTo(400));
    expect(crop.bottom, lessThanOrEqualTo(300));
  });

  test('rosto na lateral não fica cortado', () {
    const face = FaceBox(left: 340, top: 80, width: 50, height: 60);
    final crop = avatarCropRect(width: 400, height: 300, faces: const [face]);
    expect(crop.containsBox(face), isTrue);
    expect(crop.right, lessThanOrEqualTo(400));
  });

  test('rosto pequeno ganha folga e rosto grande cabe no lado menor', () {
    const small = FaceBox(left: 180, top: 40, width: 24, height: 28);
    final smallCrop = avatarCropRect(
      width: 500,
      height: 400,
      faces: const [small],
    );
    expect(smallCrop.containsBox(small), isTrue);
    expect(smallCrop.side, greaterThan(small.height));

    const large = FaceBox(left: 20, top: 10, width: 260, height: 280);
    final largeCrop = avatarCropRect(
      width: 300,
      height: 500,
      faces: const [large],
    );
    expect(largeCrop.containsBox(large), isTrue);
    expect(largeCrop.side, lessThanOrEqualTo(300));
  });

  test('vários rostos ficam com o maior e mais central', () {
    const tiny = FaceBox(left: 10, top: 10, width: 20, height: 20);
    const mainFace = FaceBox(left: 160, top: 70, width: 80, height: 90);
    const side = FaceBox(left: 300, top: 20, width: 30, height: 30);
    final picked = primaryFace(const [tiny, mainFace, side], 400, 300);
    expect(picked, same(mainFace));
    final crop = avatarCropRect(
      width: 400,
      height: 300,
      faces: const [tiny, mainFace, side],
    );
    expect(crop.containsBox(mainFace), isTrue);
  });

  test('sem rosto o retrato sobe e a paisagem fica no centro', () {
    final portrait = avatarCropRect(width: 300, height: 500);
    expect(portrait.side, 300);
    expect(portrait.top, lessThan((500 - 300) ~/ 2));
    expect(portrait.left, 0);

    final landscape = avatarCropRect(width: 500, height: 300);
    expect(landscape.side, 300);
    expect(landscape.left, 100);
    expect(landscape.top, 0);
  });

  test('foto grande de vários formatos vira jpeg 512', () async {
    final source = img.Image(width: 1800, height: 1200);
    img.fill(source, color: img.ColorRgb8(40, 90, 140));
    img.fillRect(
      source,
      x1: 700,
      y1: 80,
      x2: 1100,
      y2: 520,
      color: img.ColorRgb8(210, 170, 140),
    );
    final png = Uint8List.fromList(img.encodePng(source));
    final webp = Uint8List.fromList(img.encodeJpg(source, quality: 90));
    for (final raw in [png, webp]) {
      final jpeg = await prepareProfilePhoto(
        raw,
        detectFaces: (_) async => const [
          FaceBox(left: 740, top: 120, width: 320, height: 360),
        ],
      );
      final decoded = img.decodeJpg(jpeg)!;
      expect(decoded.width, 512);
      expect(decoded.height, 512);
      expect(jpeg.length, lessThan(profilePhotoMaxBytes));
      expect(jpeg.length, lessThan(profilePhotoTargetBytes + 40 * 1024));
    }
  });

  test('arquivo acima de 25 MB é recusado com o limite novo', () async {
    final huge = Uint8List(profilePhotoInputCap + 1);
    huge[0] = 0xFF;
    huge[1] = 0xD8;
    await expectLater(
      prepareProfilePhoto(huge),
      throwsA(
        isA<ProfilePhotoException>().having(
          (error) => error.message,
          'message',
          contains('25 MB'),
        ),
      ),
    );
  });
}
