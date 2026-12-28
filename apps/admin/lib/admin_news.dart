import 'package:flutter/material.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/news/domain/news_draft.dart';
import 'package:scapematch_admin/admin_pages.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin cadastra e edita novidades de qualquer casa, com aal2 no banco.
class AdminNewsPage extends StatefulWidget {
  const AdminNewsPage({super.key});

  @override
  State<AdminNewsPage> createState() => _AdminNewsPageState();
}

class _AdminNewsPageState extends State<AdminNewsPage> {
  List<Map<String, dynamic>> _rows = const [];
  String? _error;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await AdminNewsStore.list();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Não foi possível ler as novidades.';
      });
    }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apagar novidade?'),
        content: Text('“${row['title']}” sai da aba Novidades.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('admin-news-delete'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AdminNewsStore.remove('${row['id']}');
      await _load();
    } on Object {
      if (!mounted) return;
      setState(() => _error = 'Não foi possível apagar esta novidade.');
    }
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _AdminNewsEditor(row: row),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return AdminFrame(
      key: const Key('admin-news'),
      title: 'Novidades',
      child: _loading
          ? const Text('Carregando novidades…')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Eventos das casas. O jogador deixa de ver a linha depois do fim. O admin continua vendo para corrigir ou apagar.',
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: const Key('admin-news-new'),
                    onPressed: () => _edit(),
                    child: const Text('Nova novidade'),
                  ),
                ),
                if (_error != null) Text(_error!),
                for (final row in _rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${row['title']}'),
                    subtitle: Text(
                      [
                        '${row['venue_id']}',
                        newsCategoryLabelOf('${row['category']}'),
                        '${row['location'] ?? 'sem local'}',
                        if (row['ends_at'] != null)
                          'até ${formatNewsBrasilia(row['ends_at'])}',
                      ].join(' · '),
                    ),
                    trailing: Wrap(
                      children: [
                        IconButton(
                          tooltip: 'Editar',
                          onPressed: () => _edit(row),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Apagar',
                          onPressed: () => _delete(row),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _AdminNewsEditor extends StatefulWidget {
  const _AdminNewsEditor({this.row});

  final Map<String, dynamic>? row;

  @override
  State<_AdminNewsEditor> createState() => _AdminNewsEditorState();
}

class _AdminNewsEditorState extends State<_AdminNewsEditor> {
  late final _venue = TextEditingController(
    text: '${widget.row?['venue_id'] ?? ''}',
  );
  late final _title = TextEditingController(
    text: '${widget.row?['title'] ?? ''}',
  );
  late final _summary = TextEditingController(
    text: '${widget.row?['summary'] ?? ''}',
  );
  late final _location = TextEditingController(
    text: '${widget.row?['location'] ?? ''}',
  );
  late final _starts = TextEditingController(
    text: formatNewsBrasilia(widget.row?['starts_at']),
  );
  late final _ends = TextEditingController(
    text: formatNewsBrasilia(widget.row?['ends_at']),
  );
  late final _image = TextEditingController(
    text: '${widget.row?['image_url'] ?? ''}',
  );
  late final _source = TextEditingController(
    text: '${widget.row?['source_url'] ?? ''}',
  );
  late final _event = TextEditingController(
    text: '${widget.row?['event_url'] ?? ''}',
  );
  var _category = 'event';
  String? _error;

  @override
  void initState() {
    super.initState();
    final category = widget.row?['category'];
    if (category is String && category.isNotEmpty) _category = category;
  }

  @override
  void dispose() {
    _venue.dispose();
    _title.dispose();
    _summary.dispose();
    _location.dispose();
    _starts.dispose();
    _ends.dispose();
    _image.dispose();
    _source.dispose();
    _event.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await AdminNewsStore.save(
        id: widget.row?['id'] as String?,
        venueId: _venue.text.trim(),
        title: _title.text.trim(),
        summary: _summary.text.trim(),
        category: _category,
        location: _location.text.trim(),
        startsAt: _starts.text.trim(),
        endsAt: _ends.text.trim(),
        imageUrl: _image.text.trim(),
        sourceUrl: _source.text.trim(),
        eventUrl: _event.text.trim(),
        sourceKind: preservedNewsSourceKind(widget.row?['source_kind']),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (error) {
      setState(() {
        _error = error is String
            ? error
            : 'Não foi possível salvar esta novidade.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Novidade'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _venue,
                decoration: const InputDecoration(labelText: 'Id da casa'),
              ),
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Título'),
              ),
              TextField(
                controller: _summary,
                decoration: const InputDecoration(labelText: 'Resumo'),
              ),
              DropdownButtonFormField<String>(
                initialValue: _category,
                items: const [
                  DropdownMenuItem(value: 'event', child: Text('Evento')),
                  DropdownMenuItem(value: 'promotion', child: Text('Promoção')),
                  DropdownMenuItem(value: 'schedule', child: Text('Horário')),
                  DropdownMenuItem(value: 'new_room', child: Text('Sala nova')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _category = value);
                },
              ),
              TextField(
                controller: _location,
                decoration: const InputDecoration(labelText: 'Local'),
              ),
              TextField(
                controller: _starts,
                decoration: const InputDecoration(
                  labelText: 'Início (AAAA-MM-DD HH:MM, horário de Brasília)',
                ),
              ),
              TextField(
                controller: _ends,
                decoration: const InputDecoration(
                  labelText: 'Fim (AAAA-MM-DD HH:MM, horário de Brasília)',
                ),
              ),
              TextField(
                controller: _image,
                decoration: const InputDecoration(
                  labelText: 'Foto do evento (link ou arquivo do app)',
                ),
              ),
              TextField(
                controller: _source,
                decoration: const InputDecoration(labelText: 'Link de origem'),
              ),
              TextField(
                controller: _event,
                decoration: const InputDecoration(
                  labelText: 'Link da casa ou do evento',
                ),
              ),
              if (_error != null) Text(_error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _save, child: const Text('Salvar')),
      ],
    );
  }
}

abstract final class AdminNewsStore {
  static final memory = <Map<String, dynamic>>[];

  static Future<List<Map<String, dynamic>>> list() async {
    if (!scapeUsesLiveBackend) return List.of(memory);
    final rows = await Supabase.instance.client
        .from('news_items')
        .select()
        .order('published_at', ascending: false);
    return [for (final row in rows) Map<String, dynamic>.from(row as Map)];
  }

  static Future<void> save({
    required String? id,
    required String venueId,
    required String title,
    required String summary,
    required String category,
    required String location,
    required String startsAt,
    required String endsAt,
    required String imageUrl,
    required String sourceUrl,
    required String eventUrl,
    String sourceKind = 'manual',
  }) async {
    final problem = validateNewsDraft(
      venueId: venueId,
      title: title,
      summary: summary,
      location: location,
      startsAt: startsAt,
      endsAt: endsAt,
      imageUrl: imageUrl,
      sourceUrl: sourceUrl,
      eventUrl: eventUrl,
    );
    if (problem != null) throw problem;
    final payload = <String, dynamic>{
      'venue_id': venueId,
      'title': title,
      'summary': summary,
      'category': category,
      'location': location.isEmpty ? null : location,
      'starts_at': parseNewsBrasilia(startsAt)?.toIso8601String(),
      'ends_at': parseNewsBrasilia(endsAt)?.toIso8601String(),
      'image_url': imageUrl.isEmpty ? null : imageUrl,
      'source_url': sourceUrl.isEmpty ? null : sourceUrl,
      'event_url': eventUrl.isEmpty ? null : eventUrl,
      'source_kind': preservedNewsSourceKind(sourceKind),
    };
    if (!scapeUsesLiveBackend) {
      if (id == null) {
        memory.add({...payload, 'id': 'admin-${memory.length + 1}'});
      } else {
        final index = memory.indexWhere((row) => row['id'] == id);
        if (index >= 0) {
          memory[index] = {
            ...memory[index],
            ...payload,
            'source_kind': preservedNewsSourceKind(memory[index]['source_kind']),
          };
        }
      }
      return;
    }
    final client = Supabase.instance.client;
    if (id == null) {
      await client.from('news_items').insert(payload);
    } else {
      await client.from('news_items').update(payload).eq('id', id);
    }
  }

  static Future<void> remove(String id) async {
    if (!scapeUsesLiveBackend) {
      memory.removeWhere((row) => row['id'] == id);
      return;
    }
    await Supabase.instance.client.from('news_items').delete().eq('id', id);
  }

}
