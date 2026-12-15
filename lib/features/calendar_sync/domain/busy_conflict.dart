/// Intervalo meio aberto `[start, end)`.
///
/// Dois horários que se encostam (um termina quando o outro começa) não
/// conflitam. Não há folga extra entre jogos: a duração da sala é a que
/// está cadastrada.
class TimeWindow {
  const TimeWindow(this.start, this.end);

  final DateTime start;
  final DateTime end;

  bool overlaps(TimeWindow other) {
    return start.isBefore(other.end) && other.start.isBefore(end);
  }
}

/// Verdadeiro quando o horário da sessão cruza algum intervalo ocupado.
bool slotHitsBusy(TimeWindow slot, Iterable<TimeWindow> busy) {
  for (final block in busy) {
    if (slot.overlaps(block)) return true;
  }
  return false;
}
