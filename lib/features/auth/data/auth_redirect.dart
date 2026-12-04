import 'package:flutter/foundation.dart';
import 'package:scapematch/core/web/document_base.dart';
import 'package:scapematch/features/auth/data/auth_return_url.dart';

/// Raiz do app na web, a mesma URL do `redirectTo` do Google e do cadastro.
///
/// No celular nativo não há página para voltar: o chamador manda nulo.
String? webAuthRedirect() {
  if (!kIsWeb) return null;
  final href = documentBaseHref();
  if (href == null || href.isEmpty) return null;
  return authReturnUrl(Uri.base, href);
}
