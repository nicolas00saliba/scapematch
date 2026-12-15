/// Um intervalo ocupado lido de um arquivo iCal.
///
/// [startsAt] e [endsAt] são UTC. O fim é exclusivo: um jogo que termina
/// às 20:30 não ocupa o jogo que começa às 20:30.
class IcsEvent {
  const IcsEvent({
    required this.uid,
    required this.startsAt,
    required this.endsAt,
    required this.allDay,
  });

  final String uid;
  final DateTime startsAt;
  final DateTime endsAt;
  final bool allDay;
}

/// O que o parser deixa de fora, para a sincronização explicar o erro
/// sem guardar o texto do evento (que pode ter nome de cliente).
class IcsParseResult {
  const IcsParseResult({
    required this.events,
    required this.skippedUnknownZone,
  });

  final List<IcsEvent> events;
  final int skippedUnknownZone;
}

/// Janela e opções. O padrão olha 90 dias à frente e ignora evento de
/// dia inteiro, porque aniversário e feriado marcado o dia todo apagariam
/// a grade. A casa liga isso por sala se usa o dia inteiro para fechar.
class IcsParseOptions {
  const IcsParseOptions({
    required this.now,
    this.horizonDays = 90,
    this.includeAllDay = false,
    this.maxEvents = 2000,
  });

  final DateTime now;
  final int horizonDays;
  final bool includeAllDay;
  final int maxEvents;
}
