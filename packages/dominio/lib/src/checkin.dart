// Check-in da reserva. O QR carrega EM1. e 64 hex. O código curto
// é o fallback quando a câmera da casa não lê. Quem decide se o
// comparecimento entra é o banco: pago, sem estorno, da casa certa.

const checkinPayloadPrefix = 'EM1.';

const checkinShortAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

class ParsedCheckinCode {
  const ParsedCheckinCode.token(this.token) : shortCode = null;

  const ParsedCheckinCode.shortCode(this.shortCode) : token = null;

  final String? token;
  final String? shortCode;
}

String checkinPayload(String token) => '$checkinPayloadPrefix$token';

/// Nulo quando o texto não é um QR nem um código curto.
ParsedCheckinCode? parseCheckinCode(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  if (trimmed.toUpperCase().startsWith(checkinPayloadPrefix)) {
    final token = trimmed.substring(checkinPayloadPrefix.length).trim();
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(token)) {
      return null;
    }
    return ParsedCheckinCode.token(token.toLowerCase());
  }
  final compact = trimmed.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  if (RegExp('^[$checkinShortAlphabet]{8}\$').hasMatch(compact)) {
    return ParsedCheckinCode.shortCode(compact);
  }
  return null;
}

/// `45m 22s`. Os segundos sempre com dois dígitos.
String formatCheckinElapsed(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final minutes = safe ~/ 60;
  final rest = safe % 60;
  return '${minutes}m ${rest.toString().padLeft(2, '0')}s';
}

enum CheckinRedeemStatus {
  checkedIn,
  already,
  cancelled,
  refunded,
  unpaid,
  wrongHouse,
  notFound,
  sessionNotStarted,
  notMember,
  forbidden,
  rateLimited,
  failed,
}

CheckinRedeemStatus checkinRedeemStatusFrom(String? raw) {
  return switch (raw) {
    'checked_in' => CheckinRedeemStatus.checkedIn,
    'already' => CheckinRedeemStatus.already,
    'cancelled' => CheckinRedeemStatus.cancelled,
    'refunded' => CheckinRedeemStatus.refunded,
    'unpaid' => CheckinRedeemStatus.unpaid,
    'wrong_house' => CheckinRedeemStatus.wrongHouse,
    'not_found' => CheckinRedeemStatus.notFound,
    'session_not_started' => CheckinRedeemStatus.sessionNotStarted,
    'not_member' => CheckinRedeemStatus.notMember,
    'forbidden' => CheckinRedeemStatus.forbidden,
    'rate_limited' => CheckinRedeemStatus.rateLimited,
    _ => CheckinRedeemStatus.failed,
  };
}

String checkinRedeemMessage(
  CheckinRedeemStatus status, {
  String? playerName,
}) {
  final who = (playerName == null || playerName.trim().isEmpty)
      ? 'o jogador'
      : playerName.trim();
  return switch (status) {
    CheckinRedeemStatus.checkedIn => 'Check-in feito. $who está na sessão.',
    CheckinRedeemStatus.already => 'Check-in já feito para $who.',
    CheckinRedeemStatus.cancelled =>
      'Reserva cancelada. O check-in não entra.',
    CheckinRedeemStatus.refunded =>
      'Reserva estornada. O check-in não entra.',
    CheckinRedeemStatus.unpaid =>
      'Reserva ainda não paga. O check-in não entra.',
    CheckinRedeemStatus.wrongHouse => 'Este código é de outra casa.',
    CheckinRedeemStatus.notFound => 'Não reconheci este código.',
    CheckinRedeemStatus.sessionNotStarted => 'A sessão ainda não começou.',
    CheckinRedeemStatus.notMember => 'Essa pessoa não está no grupo.',
    CheckinRedeemStatus.forbidden =>
      'Sua conta não valida o check-in desta casa.',
    CheckinRedeemStatus.rateLimited =>
      'Muitas tentativas. Espere um instante e tente de novo.',
    CheckinRedeemStatus.failed => 'Não foi possível validar o check-in.',
  };
}

/// PDF mínimo, só texto ASCII, no mesmo espírito da nota de serviço.
List<int> checkinSouvenirPdf(List<String> lines) {
  final safe = lines
      .map(_pdfText)
      .where((line) => line.isNotEmpty)
      .toList(growable: false);
  final body = StringBuffer('BT /F1 12 Tf');
  var y = 740;
  for (final line in safe) {
    body.write(' 1 0 0 1 48 $y Tm ($line) Tj');
    y -= 22;
  }
  body.write(' ET');
  return _simplePdf(body.toString());
}

String _pdfText(String text) {
  return text
      .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ')
      .replaceAll('(', ' ')
      .replaceAll(')', ' ')
      .replaceAll('\\', ' ')
      .trim();
}

List<int> _simplePdf(String stream) {
  final objects = <String>[
    '1 0 obj<< /Type /Catalog /Pages 2 0 R >>endobj\n',
    '2 0 obj<< /Type /Pages /Kids [3 0 R] /Count 1 >>endobj\n',
    '3 0 obj<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
        '/Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>endobj\n',
    '4 0 obj<< /Length ${stream.length} >>stream\n$stream\nendstream\nendobj\n',
    '5 0 obj<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>endobj\n',
  ];
  final buffer = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[0];
  for (final object in objects) {
    offsets.add(buffer.length);
    buffer.write(object);
  }
  final xref = buffer.length;
  buffer.write('xref\n0 ${objects.length + 1}\n');
  buffer.write('0000000000 65535 f \n');
  for (var i = 1; i < offsets.length; i++) {
    buffer.write('${offsets[i].toString().padLeft(10, '0')} 00000 n \n');
  }
  buffer.write('trailer<< /Size ${objects.length + 1} /Root 1 0 R >>\n');
  buffer.write('startxref\n$xref\n%%EOF');
  return buffer.toString().codeUnits;
}
