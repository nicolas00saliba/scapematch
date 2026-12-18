import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

class CheckinCamera extends StatefulWidget {
  const CheckinCamera({super.key, required this.onCode});

  final ValueChanged<String> onCode;

  @override
  State<CheckinCamera> createState() => _CheckinCameraState();
}

class _CheckinCameraState extends State<CheckinCamera> {
  static var _views = 0;
  String? _viewType;
  JSObject? _stream;
  Timer? _timer;
  String? _note;

  @override
  void initState() {
    super.initState();
    final detector = globalContext['BarcodeDetector'];
    if (detector == null || !detector.typeofEquals('function')) {
      _note =
          'Neste navegador, use o código curto. No Chrome, a câmera lê o QR.';
      return;
    }
    _open(detector as JSFunction);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _stop(_stream);
    super.dispose();
  }

  Future<void> _open(JSFunction detectorType) async {
    try {
      final navigator = globalContext['navigator'] as JSObject;
      final media = navigator['mediaDevices'] as JSObject;
      final request = (media['getUserMedia'] as JSFunction).callAsFunction(
        media,
        {'video': {'facingMode': 'environment'}}.jsify(),
      );
      final stream = await (request as JSPromise<JSObject>).toDart;
      if (!mounted) {
        _stop(stream);
        return;
      }
      final video = _element('video');
      video['autoplay'] = true.toJS;
      video['muted'] = true.toJS;
      video['srcObject'] = stream;
      (video['setAttribute'] as JSFunction).callAsFunction(
        video,
        'playsinline'.toJS,
        'true'.toJS,
      );
      final viewType = 'checkin-camera-${_views++}';
      ui_web.platformViewRegistry.registerViewFactory(
        viewType,
        (int viewId) => video,
      );
      final detector = detectorType.callAsConstructor(
        {'formats': <String>['qr_code']}.jsify(),
      ) as JSObject;
      _stream = stream;
      _timer = Timer.periodic(const Duration(milliseconds: 400), (_) {
        _look(detector, video);
      });
      setState(() => _viewType = viewType);
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _note = 'A câmera não abriu. Digite o código curto.';
      });
    }
  }

  Future<void> _look(JSObject detector, JSObject video) async {
    if (!mounted || _timer == null) {
      return;
    }
    try {
      final request = (detector['detect'] as JSFunction).callAsFunction(
        detector,
        video,
      );
      final found = await (request as JSPromise<JSArray<JSObject?>>).toDart;
      if (found.length == 0) {
        return;
      }
      final first = found.toDart.first;
      if (first == null) {
        return;
      }
      final raw = first['rawValue'];
      if (raw == null || !raw.isA<JSString>()) {
        return;
      }
      final code = (raw as JSString).toDart;
      if (code.isEmpty) {
        return;
      }
      _timer?.cancel();
      _timer = null;
      widget.onCode(code);
    } on Object {
      return;
    }
  }

  void _stop(JSObject? stream) {
    if (stream == null) {
      return;
    }
    final tracks =
        (stream['getTracks'] as JSFunction).callAsFunction(stream)
            as JSArray<JSObject?>;
    for (final track in tracks.toDart) {
      if (track == null) {
        continue;
      }
      final stop = track['stop'];
      if (stop != null && stop.isA<JSFunction>()) {
        (stop as JSFunction).callAsFunction(track);
      }
    }
  }

  JSObject _element(String tag) {
    final document = globalContext['document'] as JSObject;
    return (document['createElement'] as JSFunction).callAsFunction(
          document,
          tag.toJS,
        )
        as JSObject;
  }

  @override
  Widget build(BuildContext context) {
    final viewType = _viewType;
    if (viewType != null) {
      return SizedBox(
        height: 220,
        child: HtmlElementView(viewType: viewType),
      );
    }
    return Text(_note ?? 'Abrindo a câmera...');
  }
}
