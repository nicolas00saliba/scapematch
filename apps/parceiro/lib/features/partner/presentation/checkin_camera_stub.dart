import 'package:flutter/widgets.dart';

class CheckinCamera extends StatelessWidget {
  const CheckinCamera({super.key, required this.onCode});

  final ValueChanged<String> onCode;

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Este navegador não lê QR pela câmera. Digite o código curto.',
      key: Key('checkin-camera-fallback'),
    );
  }
}
