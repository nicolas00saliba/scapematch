import 'package:web/web.dart';

/// O index.html tira o logo estático quando o Flutter chega na mesma pose.
void splashHoldReached() {
  window.dispatchEvent(Event('scape-splash-hold'));
}
