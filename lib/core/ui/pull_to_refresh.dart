import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Refreshable;
import 'package:scapematch/providers/repositories.dart';

/// Aviso quando o puxar para atualizar falha. Os dados antigos continuam
/// na tela.
const pullRefreshErrorMessage =
    'Não foi possível atualizar agora. Mostrando os dados anteriores.';

/// Física das listas com puxar para atualizar. Sem o `Always`, uma tela com
/// pouco conteúdo (menor que a janela) não rolaria e o gesto nunca começaria.
const pullToRefreshPhysics = AlwaysScrollableScrollPhysics();

/// Puxar para atualizar, no jeito do YouTube, do X e do Facebook: arrastar a
/// lista para baixo, além do topo, mostra a seta girando e recarrega.
///
/// [onRefresh] precisa recarregar os dados de verdade (providers ou
/// repositórios), não só reconstruir o widget. Se ela falhar, a tela mostra um
/// aviso curto e os dados antigos continuam onde estão.
///
/// O [child] precisa ser a lista que rola (ListView, SingleChildScrollView
/// ou CustomScrollView) com `physics: pullToRefreshPhysics`.
class PullToRefresh extends StatelessWidget {
  const PullToRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  Future<void> _run(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await onRefresh();
    } on Object {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(pullRefreshErrorMessage)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(onRefresh: () => _run(context), child: child);
  }
}

/// Relê [targets] no servidor e espera todos terminarem.
///
/// Antes, esquece as URLs assinadas das fotos das salas, para as fotos
/// virem renovadas. Todos os alvos são relidos mesmo se um falhar. Se algum
/// falhar, o primeiro erro sobe para o [PullToRefresh] avisar.
Future<void> reloadProviders(
  WidgetRef ref,
  Iterable<Refreshable<Future<Object?>>> targets,
) async {
  // A demonstração não tem Supabase nem URL assinada.
  if (ref.read(backendPlanProvider).connectsSupabase) {
    ref.read(roomPhotoUrlsProvider).clearCache();
    ref.read(venueCoverUrlsProvider).clearCache();
  }
  Object? firstError;
  StackTrace? firstStack;
  await Future.wait([
    for (final target in targets)
      ref
          .refresh(target)
          .then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              firstError ??= error;
              firstStack ??= stack;
            },
          ),
  ]);
  if (firstError != null) {
    Error.throwWithStackTrace(firstError!, firstStack ?? StackTrace.current);
  }
}

/// Estado vazio ou de erro que ocupa a tela toda e ainda deixa puxar para
/// atualizar. Uma vista que não rola não começa o gesto.
class PullableFill extends StatelessWidget {
  const PullableFill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: pullToRefreshPhysics,
        child: SizedBox(height: constraints.maxHeight, child: child),
      ),
    );
  }
}
