import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/news/domain/news_draft.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Novidades da unidade aberta. A casa só grava as próprias.
class PartnerNewsSection extends ConsumerStatefulWidget {
  const PartnerNewsSection({super.key, required this.snapshot});

  final PartnerSnapshot snapshot;

  @override
  ConsumerState<PartnerNewsSection> createState() => _PartnerNewsSectionState();
}

class _PartnerNewsSectionState extends ConsumerState<PartnerNewsSection> {
  List<Map<String, dynamic>> _rows = const [];
  String? _error;
  var _loading = true;

  String get _venueId => widget.snapshot.house.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PartnerNewsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot.house.id != widget.snapshot.house.id) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await PartnerNewsStore.list(_venueId);
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Não foi possível ler as novidades desta casa.';
      });
    }
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _NewsEditor(venueId: _venueId, row: row),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(String id, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apagar novidade?'),
        content: Text('“$title” sai da aba Novidades desta casa.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('partner-news-delete'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await PartnerNewsStore.remove(venueId: _venueId, id: id);
      await _load();
    } on Object {
      if (!mounted) return;
      setState(() {
        _error = 'Não foi possível apagar esta novidade.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return ListView(
      key: const Key('partner-news'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Text(
          PartnerMessages.news,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Publique eventos, horários e promoções desta unidade. O jogador vê na cidade da casa. Evento com data de fim some depois que termina.',
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('partner-news-new'),
            onPressed: () => _edit(),
            child: const Text('Nova novidade'),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!),
        ],
        const SizedBox(height: 12),
        if (_rows.isEmpty) const Text('Nenhuma novidade nesta unidade.'),
        for (final row in _rows)
          Card(
            child: ListTile(
              title: Text('${row['title']}'),
              subtitle: Text(
                [
                  newsCategoryLabelOf('${row['category']}'),
                  if (row['location'] != null) '${row['location']}',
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
                    onPressed: () => _delete('${row['id']}', '${row['title']}'),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _NewsEditor extends StatefulWidget {
  const _NewsEditor({required this.venueId, this.row});

  final String venueId;
  final Map<String, dynamic>? row;

  @override
  State<_NewsEditor> createState() => _NewsEditorState();
}

class _NewsEditorState extends State<_NewsEditor> {
  late final _title = TextEditingController(text: '${widget.row?['title'] ?? ''}');
  late final _summary = TextEditingController(
    text: '${widget.row?['summary'] ?? ''}',
  );
  late final _location = TextEditingController(
    text: '${widget.row?['location'] ?? ''}',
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
  late final _starts = TextEditingController(
    text: formatNewsBrasilia(widget.row?['starts_at']),
  );
  late final _ends = TextEditingController(
    text: formatNewsBrasilia(widget.row?['ends_at']),
  );
  var _category = 'event';
  String? _error;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    final category = widget.row?['category'];
    if (category is String && category.isNotEmpty) _category = category;
  }

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _location.dispose();
    _image.dispose();
    _source.dispose();
    _event.dispose();
    _starts.dispose();
    _ends.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await PartnerNewsStore.save(
        venueId: widget.venueId,
        id: widget.row?['id'] as String?,
        title: _title.text,
        summary: _summary.text,
        category: _category,
        location: _location.text,
        imageUrl: _image.text,
        sourceUrl: _source.text,
        eventUrl: _event.text,
        startsAt: _starts.text,
        endsAt: _ends.text,
        sourceKind: preservedNewsSourceKind(widget.row?['source_kind']),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is String
            ? error
            : 'Não foi possível salvar esta novidade.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.row == null ? 'Nova novidade' : 'Editar novidade'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('partner-news-title'),
                controller: _title,
                decoration: const InputDecoration(labelText: 'Título'),
              ),
              TextField(
                controller: _summary,
                decoration: const InputDecoration(labelText: 'Resumo'),
                maxLines: 3,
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
                controller: _location,
                decoration: const InputDecoration(labelText: 'Local'),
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
                decoration: const InputDecoration(labelText: 'Link da casa ou do evento'),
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
        FilledButton(
          key: const Key('partner-news-save'),
          onPressed: _saving ? null : _save,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

/// Leitura e escrita das novidades. Demo fica na memória; o app real usa o banco.
abstract final class PartnerNewsStore {
  static final _memory = <String, List<Map<String, dynamic>>>{};

  static Future<List<Map<String, dynamic>>> list(String venueId) async {
    if (!scapeUsesLiveBackend) {
      return List.of(_memory[venueId] ?? const []);
    }
    final rows = await Supabase.instance.client
        .from('news_items')
        .select()
        .eq('venue_id', venueId)
        .order('published_at', ascending: false);
    return [
      for (final row in rows) Map<String, dynamic>.from(row as Map),
    ];
  }

  static Future<void> save({
    required String venueId,
    required String? id,
    required String title,
    required String summary,
    required String category,
    required String location,
    required String imageUrl,
    required String sourceUrl,
    required String eventUrl,
    required String startsAt,
    required String endsAt,
    String sourceKind = 'manual',
  }) async {
    final problem = validateNewsDraft(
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
      'title': title.trim(),
      'summary': summary.trim(),
      'category': category,
      'location': location.trim().isEmpty ? null : location.trim(),
      'image_url': imageUrl.trim().isEmpty ? null : imageUrl.trim(),
      'source_url': sourceUrl.trim().isEmpty ? null : sourceUrl.trim(),
      'event_url': eventUrl.trim().isEmpty ? null : eventUrl.trim(),
      'starts_at': parseNewsBrasilia(startsAt)?.toIso8601String(),
      'ends_at': parseNewsBrasilia(endsAt)?.toIso8601String(),
      'source_kind': preservedNewsSourceKind(sourceKind),
    };
    if (!scapeUsesLiveBackend) {
      final rows = _memory.putIfAbsent(venueId, () => []);
      if (id == null) {
        rows.add({...payload, 'id': 'demo-${rows.length + 1}'});
      } else {
        final index = rows.indexWhere((row) => row['id'] == id);
        if (index >= 0) {
          rows[index] = {
            ...rows[index],
            ...payload,
            'source_kind': preservedNewsSourceKind(rows[index]['source_kind']),
          };
        }
      }
      return;
    }
    final client = Supabase.instance.client;
    if (id == null) {
      await client.from('news_items').insert(payload);
    } else {
      await client
          .from('news_items')
          .update(payload)
          .eq('id', id)
          .eq('venue_id', venueId);
    }
  }

  static Future<void> remove({required String venueId, required String id}) async {
    if (!scapeUsesLiveBackend) {
      _memory[venueId]?.removeWhere((row) => row['id'] == id);
      return;
    }
    await Supabase.instance.client
        .from('news_items')
        .delete()
        .eq('id', id)
        .eq('venue_id', venueId);
  }

}
