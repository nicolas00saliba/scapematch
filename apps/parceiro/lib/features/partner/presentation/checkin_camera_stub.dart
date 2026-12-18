import 'package:flutter/widgets.dart';

class CheckinCamera extends StatelessWidget {
  const CheckinCamera({super.key, required this.onCode});

  final ValueChanged<String> onCode;

  @override
  Widget build(BuildContext context) {
    return const Text(
      'A câmera abre no Chrome da casa. Digite o código curto se preferir.',
      key: Key('checkin-camera-fallback'),
    );
  }
}
