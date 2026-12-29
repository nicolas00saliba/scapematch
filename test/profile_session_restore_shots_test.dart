import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/data/profile_avatar_store.dart';
import 'package:scapematch/features/account/presentation/account_screen.dart';
import 'package:scapematch/features/auth/data/supabase_auth_repository.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/pump_app.dart';

const _user = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _photo =
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/$_user/avatar.jpg?v=11';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await profileAvatarStore.load();
  });

  testWidgets('grava a Conta em 390x844 nos três estados da foto', (
    tester,
  ) async {
    final jpeg = Uint8List.fromList(
      img.encodeJpg(
        img.Image(width: 64, height: 64)..clear(img.ColorRgb8(15, 76, 74)),
      ),
    );
    HttpOverrides.global = _JpegOverrides(jpeg);
    addTearDown(() => HttpOverrides.global = null);
    await tester.runAsync(_loadFonts);

    final loading = Completer<void>();
    final loadingHarness = await _openSession(
      profile: _profile(avatar: _photo),
      hold: loading,
    );
    await _openAccount(tester, loadingHarness.repo);
    expect(find.text('Carregando foto'), findsOneWidget);
    expect(find.text('Sem foto ainda'), findsNothing);
    await _capture(tester, 'conta-390-carregando');
    loading.complete();
    await tester.pumpAndSettle();

    final photoHarness = await _openSession(profile: _profile(avatar: _photo));
    await _openAccount(tester, photoHarness.repo);
    expect(find.text('Sua foto no EscapeMatch'), findsOneWidget);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    await _capture(tester, 'conta-390-com-foto');

    final emptyHarness = await _openSession(profile: _profile(avatar: null));
    await _openAccount(tester, emptyHarness.repo);
    expect(find.text('Sem foto ainda'), findsOneWidget);
    await _capture(tester, 'conta-390-sem-foto');
  });
}

Future<void> _openAccount(
  WidgetTester tester,
  SupabaseAuthRepository repo,
) async {
  await pumpScapeMatch(
    tester,
    viewport: const Size(390, 844),
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
  );
  await tester.tap(find.byKey(AppKeys.accountTab));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _capture(WidgetTester tester, String name) async {
  final preferred = Directory('/opt/cursor/artifacts');
  final dir = () {
    try {
      preferred.createSync(recursive: true);
      return preferred;
    } catch (_) {
      return Directory.systemTemp.createTempSync('conta-foto');
    }
  }();
  RenderRepaintBoundary? boundary;
  tester.element(find.byType(AccountScreen)).visitAncestorElements((ancestor) {
    final render = ancestor.renderObject;
    if (render is RenderRepaintBoundary && render.size.height > 200) {
      boundary = render;
      return false;
    }
    return true;
  });
  expect(boundary, isNotNull);
  final image = await tester.runAsync(() => boundary!.toImage(pixelRatio: 2));
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

Future<void> _loadFonts() async {
  const dir = '/opt/flutter/bin/cache/artifacts/material_fonts';
  final flutterFonts =
      '/home/ubuntu/develop/flutter/bin/cache/artifacts/material_fonts';
  final root = File('$dir/Roboto-Regular.ttf').existsSync()
      ? dir
      : flutterFonts;
  if (!File('$root/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$root/$name').readAsBytesSync();
    return ByteData.view(Uint8List.fromList(data).buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'))
    ..addFont(bytes('Roboto-Black.ttf'));
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('MaterialIcons-Regular.otf'));
  await roboto.load();
  await icons.load();
}

Map<String, dynamic> _profile({required String? avatar}) {
  return {
    'display_name': 'Ana Foto',
    'birth_date': '1991-02-03',
    'username': 'anafoto',
    'avatar_url': avatar,
  };
}

Future<_Harness> _openSession({
  required Map<String, dynamic> profile,
  Completer<void>? hold,
}) async {
  final fake = _ProfileHttp(profile: profile, hold: hold);
  final client = SupabaseClient(
    'https://example.supabase.co',
    'anon-test',
    httpClient: fake,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': 'token-$_user',
      'token_type': 'bearer',
      'refresh_token': 'refresh-$_user',
      'user': {
        'id': _user,
        'aud': 'authenticated',
        'email': 'ana@exemplo.invalid',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {
          'provider': 'email',
          'providers': ['email'],
        },
        'user_metadata': {'display_name': 'Ana Auth'},
        'identities': [
          {
            'id': _user,
            'user_id': _user,
            'identity_id': _user,
            'provider': 'email',
            'identity_data': <String, dynamic>{},
            'created_at': '2026-01-01T00:00:00Z',
            'last_sign_in_at': '2026-01-01T00:00:00Z',
          },
        ],
      },
    }),
  );
  return _Harness(SupabaseAuthRepository(client));
}

class _Harness {
  _Harness(this.repo);
  final SupabaseAuthRepository repo;
}

class _ProfileHttp extends http.BaseClient {
  _ProfileHttp({required this.profile, this.hold});

  final Map<String, dynamic> profile;
  final Completer<void>? hold;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.contains('/profiles')) {
      final waiter = hold;
      if (waiter != null) await waiter.future;
      return http.StreamedResponse(
        Stream<List<int>>.value(utf8.encode(jsonEncode([profile]))),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode('[]')),
      200,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }
}

class _JpegOverrides extends HttpOverrides {
  _JpegOverrides(this.jpeg);
  final Uint8List jpeg;

  @override
  HttpClient createHttpClient(SecurityContext? context) => _JpegClient(jpeg);
}

class _JpegClient extends Fake implements HttpClient {
  _JpegClient(this.jpeg);
  final Uint8List jpeg;

  @override
  set autoUncompress(bool value) {}

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _JpegRequest(jpeg);
}

class _JpegRequest extends Fake implements HttpClientRequest {
  _JpegRequest(this.jpeg);
  final Uint8List jpeg;

  @override
  HttpHeaders get headers => _JpegHeaders();

  @override
  Future<HttpClientResponse> close() async => _JpegResponse(jpeg);
}

class _JpegHeaders extends Fake implements HttpHeaders {
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _JpegResponse extends Fake implements HttpClientResponse {
  _JpegResponse(this.jpeg);
  final Uint8List jpeg;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  int get contentLength => jpeg.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(jpeg).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}
