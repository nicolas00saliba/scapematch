// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:scapematch/core/ui/capped_decode.dart';

/// [NetworkImage] que decodifica no máximo [maxWidth] px.
///
/// Continua sendo [NetworkImage]. O arquivo privado do Flutter não entra aqui.
class CappedNetworkImage extends ImageProvider<NetworkImage>
    implements NetworkImage {
  const CappedNetworkImage(
    this.url, {
    this.maxWidth = photoDecodeCap,
    this.scale = 1.0,
    this.headers,
  });

  @override
  final String url;

  @override
  final double scale;

  @override
  final Map<String, String>? headers;

  final int maxWidth;

  @override
  WebHtmlElementStrategy get webHtmlElementStrategy =>
      WebHtmlElementStrategy.never;

  static final HttpClient _client = HttpClient()..autoUncompress = false;

  @override
  Future<NetworkImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<NetworkImage>(this);
  }

  int get _width => maxWidth;

  @override
  ImageStreamCompleter loadBuffer(
    NetworkImage key,
    DecoderBufferCallback decode,
  ) {
    final width = key is CappedNetworkImage ? key._width : _width;
    return MultiFrameImageStreamCompleter(
      codec: _bytes(key).then((buffer) => decode(buffer, cacheWidth: width)),
      scale: key.scale,
      debugLabel: key.url,
    );
  }

  @override
  ImageStreamCompleter loadImage(
    NetworkImage key,
    ImageDecoderCallback decode,
  ) {
    final width = key is CappedNetworkImage ? key._width : _width;
    return MultiFrameImageStreamCompleter(
      codec: _bytes(key).then(
        (buffer) => decode(
          buffer,
          getTargetSize: (int imageWidth, int imageHeight) =>
              capTargetSize(imageWidth, imageHeight, width),
        ),
      ),
      scale: key.scale,
      debugLabel: key.url,
    );
  }

  Future<ui.ImmutableBuffer> _bytes(NetworkImage key) async {
    final request = await _client.getUrl(Uri.parse(key.url));
    key.headers?.forEach(request.headers.add);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw NetworkImageLoadException(
        statusCode: response.statusCode,
        uri: Uri.parse(key.url),
      );
    }
    final bytes = await consolidateHttpClientResponseBytes(response);
    return ui.ImmutableBuffer.fromUint8List(bytes);
  }

  @override
  bool operator ==(Object other) {
    return other is CappedNetworkImage &&
        other.url == url &&
        other.scale == scale &&
        other.maxWidth == maxWidth;
  }

  @override
  int get hashCode => Object.hash(url, scale, maxWidth);
}

NetworkImage cappedNetworkImage(String url, {int maxWidth = photoDecodeCap}) {
  return CappedNetworkImage(url, maxWidth: maxWidth);
}
