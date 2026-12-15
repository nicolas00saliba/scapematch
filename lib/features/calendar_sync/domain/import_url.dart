/// De onde a casa cola o endereço da agenda.
enum CalendarFeedKind { ical, googleCalendar }

/// Mensagem para a casa, ou nulo quando o endereço pode ser guardado.
///
/// O endereço secreto do Google Agenda é uma chave. Recusamos http,
/// localhost e IP privado aqui; a função de sincronização confere de novo
/// antes de buscar.
String? validateFeedUrl(CalendarFeedKind kind, String raw) {
  final text = raw.trim();
  if (text.isEmpty) return 'Cole o endereço da agenda.';
  if (text.length > 2000) return 'Esse endereço é longo demais.';
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return 'Esse endereço não é um link.';
  }
  if (uri.scheme != 'https') {
    return 'O endereço precisa começar com https.';
  }
  if (uri.userInfo.isNotEmpty) {
    return 'Tire o usuário e a senha do endereço.';
  }
  final host = uri.host.toLowerCase();
  if (_blockedHost(host) || _privateIp(host)) {
    return 'Esse endereço não é uma agenda pública.';
  }
  if (kind == CalendarFeedKind.googleCalendar &&
      host != 'calendar.google.com') {
    return 'No Google Agenda, copie o endereço secreto em formato iCal. Ele começa com calendar.google.com.';
  }
  return null;
}

bool _blockedHost(String host) {
  return host == 'localhost' ||
      host.endsWith('.localhost') ||
      host.endsWith('.local') ||
      host.endsWith('.internal') ||
      host == 'metadata.google.internal' ||
      host == 'metadata.google.com';
}

bool _privateIp(String host) {
  final v4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');
  final match = v4.firstMatch(host);
  if (match == null) {
    final lower = host.toLowerCase();
    return lower == '::1' || lower == '[::1]';
  }
  final parts = [for (var i = 1; i <= 4; i++) int.parse(match.group(i)!)];
  if (parts.any((part) => part > 255)) return true;
  final a = parts[0];
  final b = parts[1];
  if (a == 10 || a == 127 || a == 0) return true;
  if (a == 169 && b == 254) return true;
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 192 && b == 168) return true;
  if (a == 100 && b >= 64 && b <= 127) return true;
  return false;
}
