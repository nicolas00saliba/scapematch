import 'package:scapematch/core/time/region_time.dart';

/// Regras do banco para gravar uma novidade, com mensagem em português.
///
/// Título 2–120, resumo 2–400, local vazio ou 2–160, fim não antes do
/// início, links nulos ou http(s) com host. A foto aceita link http(s)
/// ou arquivo `assets/` do app.
String? validateNewsDraft({
  required String title,
  required String summary,
  required String location,
  required String startsAt,
  required String endsAt,
  required String imageUrl,
  required String sourceUrl,
  required String eventUrl,
  String venueId = 'casa',
}) {
  if (venueId.trim().isEmpty) {
    return 'Informe a casa desta novidade.';
  }
  final cleanTitle = title.trim();
  if (cleanTitle.length < 2 || cleanTitle.length > 120) {
    return 'O título precisa ter de 2 a 120 caracteres.';
  }
  final cleanSummary = summary.trim();
  if (cleanSummary.length < 2 || cleanSummary.length > 400) {
    return 'O resumo precisa ter de 2 a 400 caracteres.';
  }
  final cleanLocation = location.trim();
  if (cleanLocation.isNotEmpty &&
      (cleanLocation.length < 2 || cleanLocation.length > 160)) {
    return 'O local precisa ter de 2 a 160 caracteres.';
  }
  final start = parseNewsBrasilia(startsAt);
  if (startsAt.trim().isNotEmpty && start == null) {
    return 'Use o início no formato AAAA-MM-DD HH:MM, no horário de Brasília.';
  }
  final end = parseNewsBrasilia(endsAt);
  if (endsAt.trim().isNotEmpty && end == null) {
    return 'Use o fim no formato AAAA-MM-DD HH:MM, no horário de Brasília.';
  }
  if (start != null && end != null && end.isBefore(start)) {
    return 'A data final não pode ser anterior à inicial.';
  }
  final image = imageUrl.trim();
  if (image.isNotEmpty &&
      !image.startsWith('assets/') &&
      !newsHttpUrl.hasMatch(image)) {
    return 'A foto precisa ser um link http ou https, ou um arquivo do app.';
  }
  if (!_optionalHttp(sourceUrl)) {
    return 'O link de origem precisa começar com http:// ou https://.';
  }
  if (!_optionalHttp(eventUrl)) {
    return 'O link da casa ou do evento precisa começar com http:// ou https://.';
  }
  return null;
}

/// Mesma regra de `news_items_source_url_http` e `news_items_event_url_http`.
final newsHttpUrl = RegExp(r'^https?://[^/]+', caseSensitive: false);

bool _optionalHttp(String raw) {
  final text = raw.trim();
  return text.isEmpty || newsHttpUrl.hasMatch(text);
}

/// Lê `AAAA-MM-DD HH:MM` como horário de Brasília e devolve o instante UTC.
DateTime? parseNewsBrasilia(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})$',
  ).firstMatch(text);
  if (match == null) return null;
  final wall = DateTime(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
    int.parse(match[4]!),
    int.parse(match[5]!),
  );
  if (wall.year != int.parse(match[1]!) ||
      wall.month != int.parse(match[2]!) ||
      wall.day != int.parse(match[3]!) ||
      wall.hour != int.parse(match[4]!) ||
      wall.minute != int.parse(match[5]!)) {
    return null;
  }
  return RegionTime.current.toUtcInstant(wall);
}

/// Mostra um instante gravado no horário de Brasília.
String formatNewsBrasilia(Object? raw) {
  if (raw == null) return '';
  final parsed = raw is DateTime ? raw : DateTime.tryParse('$raw');
  if (parsed == null) return '$raw';
  final wall = RegionTime.current.wallClock(parsed.toUtc());
  String two(int value) => value.toString().padLeft(2, '0');
  return '${wall.year}-${two(wall.month)}-${two(wall.day)} ${two(wall.hour)}:${two(wall.minute)}';
}

/// Categoria gravada no banco, em português.
String newsCategoryLabelOf(String raw) {
  return switch (raw) {
    'new_room' => 'Sala nova',
    'schedule' => 'Horário',
    'promotion' => 'Promoção',
    'event' => 'Evento',
    _ => 'Novidade',
  };
}

/// Origem já gravada. Edição não troca Instagram ou site por cadastro manual.
String preservedNewsSourceKind(Object? raw) {
  final text = '$raw'.trim();
  if (text == 'instagram' || text == 'website' || text == 'manual') {
    return text;
  }
  return 'manual';
}
