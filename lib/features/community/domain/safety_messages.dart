import 'package:scapematch/features/groups/presentation/group_messages.dart';

/// Recusas de denúncia e bloqueio, em português, sem o texto cru do servidor.
String reportFailureMessage(Object error) {
  final text = error.toString().toLowerCase();
  if (text.contains('duplicate report')) {
    return 'Você já denunciou esta pessoa neste grupo.';
  }
  if (text.contains('too many reports')) {
    return 'Você enviou denúncias demais nesta hora. Tente de novo mais tarde.';
  }
  if (text.contains('not in group')) {
    return 'Só dá para denunciar quem está neste grupo.';
  }
  if (text.contains('invalid reason')) {
    return 'O motivo da denúncia precisa ter entre 1 e 280 caracteres.';
  }
  if (text.contains('invalid report')) {
    return 'Não foi possível enviar esta denúncia.';
  }
  if (text.contains('not authenticated')) {
    return 'Entre na conta para denunciar.';
  }
  if (text.contains('user not found') || text.contains('group not found')) {
    return 'Não encontramos essa pessoa ou este grupo.';
  }
  if (text.contains('denúncia real precisa do servidor')) {
    return 'A denúncia precisa do servidor. Tente de novo.';
  }
  return 'Não foi possível enviar a denúncia. Tente de novo.';
}

String blockFailureMessage(String raw) {
  final text = raw.toLowerCase();
  if (text.contains('invalid user')) {
    return 'Não dá para bloquear esta conta.';
  }
  if (text.contains('user not found')) {
    return 'Não encontramos essa pessoa.';
  }
  if (text.contains('not authenticated')) {
    return 'Entre na conta para bloquear.';
  }
  if (raw.contains('Você não pode') ||
      raw.startsWith('Não ') ||
      raw.startsWith('Entre ')) {
    return raw;
  }
  return GroupMessages.actionFailed;
}
