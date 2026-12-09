import 'package:scapematch/core/sharing/safe_external_url.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abre o link fora da tela atual.
///
/// Na web, [webOnlyWindowName] `_blank` abre outra aba. No celular,
/// [LaunchMode.externalApplication] abre o app correspondente.
/// Esquema fora de http/https, ou sem host, é ignorado.
/// No teste não há plugin, então devolve falso.
Future<bool> launchExternalUrl(Uri uri) async {
  if (!isSafeExternalWebUrl(uri)) return false;
  try {
    return await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
  } catch (_) {
    return false;
  }
}

/// OAuth da PagBank na mesma aba. O retorno em `/pagbank/retorno`
/// grava a conta e abre o painel já ligado, sem outro passo.
/// Esquema fora de http/https, ou sem host, é ignorado.
Future<bool> launchPagbankConnect(Uri uri) async {
  if (!isSafeExternalWebUrl(uri)) return false;
  try {
    return await launchUrl(
      uri,
      mode: LaunchMode.platformDefault,
      webOnlyWindowName: '_self',
    );
  } catch (_) {
    return false;
  }
}
