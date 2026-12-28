import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch_admin/admin_api.dart';
import 'package:scapematch_admin/admin_pages.dart';

class DenunciasPage extends ConsumerStatefulWidget {
  const DenunciasPage({super.key});

  @override
  ConsumerState<DenunciasPage> createState() => _DenunciasPageState();
}

class _DenunciasPageState extends ConsumerState<DenunciasPage> {
  List<UserReportRow> _rows = const [];
  String? _error;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await ref.read(adminApiProvider).userReports();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _error = null;
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _error = 'Não foi possível carregar as denúncias. Tente de novo.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminFrame(
      title: 'Denúncias',
      key: const Key('admin-denuncias'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Fila das denúncias enviadas pelos jogadores. Só abre com o segundo fator.',
          ),
          const SizedBox(height: 16),
          if (_loading) const Text('Carregando denúncias…'),
          if (_error != null) Text(_error!),
          if (!_loading && _error == null && _rows.isEmpty)
            const Text('Nenhuma denúncia agora.'),
          for (final row in _rows) ...[
            Card(
              child: ListTile(
                title: Text(row.reason),
                subtitle: Text(
                  'Grupo ${row.groupId}\nAutor ${row.reporterId}\nAlvo ${row.targetId}',
                ),
                isThreeLine: true,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
