import 'package:web/web.dart';

/// A cortina do HTML fica até a splash do celular chegar na pose de repouso.
void splashKeep() {
  window.dispatchEvent(Event('scape-splash-keep'));
}

/// O index.html tira o logo estático quando o Flutter chega na mesma pose.
void splashHoldReached() {
  window.dispatchEvent(Event('scape-splash-hold'));
}
