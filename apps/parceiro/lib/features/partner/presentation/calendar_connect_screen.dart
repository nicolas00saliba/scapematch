import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/time/region_time.dart';
import 'package:scapematch/features/calendar_sync/domain/import_url.dart';
import 'package:scapematch/features/calendar_sync/domain/offstation_schedule.dart';
import 'package:scapematch_parceiro/features/partner/data/calendar_sync_repository.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/domain/room_calendar.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_palette.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Tela em que a casa liga a agenda que já usa à sala do EscapeMatch.
class CalendarConnectPage extends ConsumerStatefulWidget {
  const CalendarConnectPage({super.key, required this.snapshot});

  final PartnerSnapshot snapshot;

  @override
  ConsumerState<CalendarConnectPage> createState() =>
      _CalendarConnectPageState();
}

class _CalendarConnectPageState extends ConsumerState<CalendarConnectPage> {
  List<CalendarRoomChoice>? _rooms;
  List<CalendarUnmappedActivity> _unmapped = const [];
  String? _error;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      if (_rooms == null) _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(calendarSyncRepositoryProvider);
      final links = await repo.list(widget.snapshot.house.id);
      var unmapped = const <CalendarUnmappedActivity>[];
      try {
        unmapped = await repo.unmapped(widget.snapshot.house.id);
      } on Object {
        unmapped = const [];
      }
      if (!mounted) return;
      final byRoom = {for (final link in links) link.roomId: link};
      final rooms = <CalendarRoomChoice>[];
      for (var index = 0; index < widget.snapshot.rooms.length; index++) {
        final room = widget.snapshot.rooms[index];
        final link = byRoom[room.id];
        var upcoming = const <CalendarBusySpan>[];
        if (link != null) {
          try {
            upcoming = await ref
                .read(calendarSyncRepositoryProvider)
                .preview(room.id);
          } on Object {
            upcoming = const [];
          }
        }
        rooms.add(
          CalendarRoomChoice(
            id: room.id,
            name: room.name,
            durationMinutes: room.durationMinutes,
            accent: room.accent == 0
                ? agendaPalette[index % agendaPalette.length]
                : room.accent,
            link: link?.copyWith(upcoming: upcoming),
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _unmapped = unmapped;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = calendarSyncError(error);
        _loading = false;
        _rooms = [
          for (var index = 0; index < widget.snapshot.rooms.length; index++)
            CalendarRoomChoice(
              id: widget.snapshot.rooms[index].id,
              name: widget.snapshot.rooms[index].name,
              durationMinutes: widget.snapshot.rooms[index].durationMinutes,
              accent: widget.snapshot.rooms[index].accent == 0
                  ? agendaPalette[index % agendaPalette.length]
                  : widget.snapshot.rooms[index].accent,
            ),
        ];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final live = ref.read(
      calendarSyncRepositoryProvider,
    ) is SupabaseCalendarSyncRepository;
    return CalendarConnectScreen(
      houseName: widget.snapshot.house.name,
      live: live,
      notice: _error,
      rooms: _rooms ?? const [],
      unmapped: _unmapped,
      onConnect: (draft, hadExport) async {
        final repo = ref.read(calendarSyncRepositoryProvider);
        try {
          var link = await repo.connect(draft);
          if (!hadExport) {
            final url = await repo.rotateExport(link.id);
            link = link.copyWith(exportUrl: url, hasExport: true);
          }
          final upcoming = await repo.preview(draft.roomId);
          return link.copyWith(upcoming: upcoming, clearError: true);
        } on Object catch (error) {
          throw StateError(calendarSyncError(error));
        }
      },
      onRotate: (connectionId) async {
        return ref
            .read(calendarSyncRepositoryProvider)
            .rotateExport(connectionId);
      },
      onSync: (connectionId) async {
        final repo = ref.read(calendarSyncRepositoryProvider);
        await repo.syncNow(connectionId);
        await _load();
      },
      onDisconnect: (connectionId) async {
        await ref.read(calendarSyncRepositoryProvider).disconnect(connectionId);
        await _load();
      },
    );
  }
}

class CalendarConnectScreen extends StatefulWidget {
  const CalendarConnectScreen({
    super.key,
    required this.houseName,
    required this.live,
    required this.rooms,
    this.unmapped = const [],
    required this.onConnect,
    required this.onRotate,
    required this.onSync,
    required this.onDisconnect,
    this.notice,
  });

  final String houseName;
  final bool live;
  final String? notice;
  final List<CalendarRoomChoice> rooms;
  final List<CalendarUnmappedActivity> unmapped;
  final Future<RoomCalendarLink> Function(
    CalendarConnectDraft draft,
    bool hadExport,
  )
  onConnect;
  final Future<String> Function(String connectionId) onRotate;
  final Future<void> Function(String connectionId) onSync;
  final Future<void> Function(String connectionId) onDisconnect;

  @override
  State<CalendarConnectScreen> createState() => _CalendarConnectScreenState();
}

class _CalendarConnectScreenState extends State<CalendarConnectScreen> {
  late List<CalendarRoomChoice> _rooms;
  late String _roomId;
  var _source = _Source.google;
  var _interval = 15;
  var _horizon = 90;
  var _allDay = false;
  var _busy = false;
  String? _error;
  final _url = TextEditingController();
  final _project = TextEditingController();
  final _roomKey = TextEditingController();
  final _apiKey = TextEditingController();
  final _fantasy = TextEditingController();
  final _pk = TextEditingController();

  @override
  void initState() {
    super.initState();
    _rooms = [...widget.rooms];
    _roomId = _rooms.isEmpty ? '' : _rooms.first.id;
    _applyRoom();
  }

  @override
  void didUpdateWidget(CalendarConnectScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rooms != oldWidget.rooms) {
      _rooms = [...widget.rooms];
    }
  }

  @override
  void dispose() {
    _url.dispose();
    _project.dispose();
    _roomKey.dispose();
    _apiKey.dispose();
    _fantasy.dispose();
    _pk.dispose();
    super.dispose();
  }

  CalendarRoomChoice? get _room {
    for (final room in _rooms) {
      if (room.id == _roomId) return room;
    }
    return _rooms.isEmpty ? null : _rooms.first;
  }

  void _applyRoom() {
    final link = _room?.link;
    _source = switch (link?.provider) {
      'ical' => _Source.ical,
      'elementar_firestore' => _Source.elementar,
      'offstation_adrena' => _Source.offstation,
      _ => _Source.google,
    };
    _interval = link?.intervalMinutes ?? 15;
    if (_source == _Source.offstation &&
        _interval < offstationMinIntervalMinutes) {
      _interval = offstationMinIntervalMinutes;
    }
    _horizon = link?.horizonDays ?? 90;
    _allDay = link?.importAllDay ?? false;
    _error = link?.lastError;
    _fantasy.text = link?.publicConfig['fantasyName'] ?? '';
    _pk.text = link?.publicConfig['pkAdventure'] ?? '';
  }

  Future<void> _submit() async {
    final room = _room;
    if (room == null) return;
    final provider = switch (_source) {
      _Source.google => 'google_calendar',
      _Source.ical => 'ical',
      _Source.elementar => 'elementar_firestore',
      _Source.offstation => 'offstation_adrena',
    };
    if (_source == _Source.offstation) {
      final problem = validateOffstationLink(
        fantasyName: _fantasy.text,
        pkAdventure: _pk.text,
        intervalMinutes: _interval,
      );
      if (problem != null) {
        setState(() => _error = problem);
        return;
      }
    } else if (_source != _Source.elementar) {
      final problem = validateFeedUrl(
        _source == _Source.google
            ? CalendarFeedKind.googleCalendar
            : CalendarFeedKind.ical,
        _url.text,
      );
      if (problem != null) {
        setState(() => _error = problem);
        return;
      }
    } else if (_project.text.trim().isEmpty || _roomKey.text.trim().isEmpty) {
      setState(
        () => _error = 'Informe o projeto do Firebase e a chave da sala.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final link = await widget.onConnect(
        CalendarConnectDraft(
          roomId: room.id,
          provider: provider,
          secret: switch (_source) {
            _Source.elementar => _apiKey.text,
            _Source.offstation => '',
            _ => _url.text,
          },
          intervalMinutes: _interval,
          importAllDay: _source == _Source.offstation ? false : _allDay,
          horizonDays: _horizon,
          publicConfig: switch (_source) {
            _Source.elementar => {
              'projectId': _project.text.trim(),
              'roomKey': _roomKey.text.trim(),
            },
            _Source.offstation => {
              'fantasyName': _fantasy.text.trim(),
              'pkAdventure': _pk.text.trim(),
            },
            _ => const <String, String>{},
          },
        ),
        room.link?.hasExport ?? false,
      );
      if (!mounted) return;
      setState(() {
        _rooms = [
          for (final item in _rooms)
            if (item.id == room.id)
              CalendarRoomChoice(
                id: item.id,
                name: item.name,
                durationMinutes: item.durationMinutes,
                accent: item.accent,
                link: link,
              )
            else
              item,
        ];
        _url.clear();
        _apiKey.clear();
        _busy = false;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = calendarSyncError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final room = _room;
    final link = room?.link;
    final wide = MediaQuery.sizeOf(context).width >= 880;
    return Scaffold(
      key: PartnerKeys.calendarConnectScreen,
      appBar: AppBar(title: const Text('Agenda da casa')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Lead(houseName: widget.houseName),
                  if (!widget.live) ...[
                    const SizedBox(height: 12),
                    const _Note(
                      text: 'Neste modo de demonstração o formulário funciona, mas a busca não sai para a internet. No ar, a mesma tela grava a agenda da casa.',
                    ),
                  ],
                  if (widget.notice != null) ...[
                    const SizedBox(height: 12),
                    _Note(text: widget.notice!, warn: true),
                  ],
                  if (widget.unmapped.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _Note(
                      warn: true,
                      text:
                          'A Offstation tem atividades sem sala no EscapeMatch. Nada foi publicado: ${widget.unmapped.map((item) => '${item.title} (código ${item.externalId})').join(', ')}.',
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (_rooms.isEmpty)
                    Text(
                      'Cadastre uma sala antes de ligar a agenda.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in _rooms)
                          ChoiceChip(
                            avatar: CircleAvatar(
                              backgroundColor: Color(item.accent),
                              radius: 6,
                            ),
                            label: Text(item.name),
                            selected: item.id == _roomId,
                            onSelected: (_) {
                              setState(() {
                                _roomId = item.id;
                                _applyRoom();
                                _url.clear();
                              });
                            },
                          ),
                      ],
                    ),
                  if (link != null && link.groupOverlapCount > 0) ...[
                    const SizedBox(height: 14),
                    _Note(
                      warn: true,
                      text:
                          'Há ${link.groupOverlapCount == 1 ? '1 reserva' : '${link.groupOverlapCount} reservas'} no EscapeMatch que também ${link.groupOverlapCount == 1 ? 'está ocupada' : 'estão ocupadas'} na agenda da casa. Ela continua valendo. Nada foi cancelado. Combine com a equipe antes do horário.',
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _importCard(link)),
                        const SizedBox(width: 16),
                        Expanded(child: _exportCard(link)),
                      ],
                    )
                  else ...[
                    _importCard(link),
                    const SizedBox(height: 16),
                    _exportCard(link),
                  ],
                  const SizedBox(height: 22),
                  const _PlatformNotes(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _importCard(RoomCalendarLink? link) {
    final scheme = Theme.of(context).colorScheme;
    return _Panel(
      title: 'Trazer horários ocupados',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'O que estiver ocupado lá some para quem for reservar no EscapeMatch.',
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final source in _Source.values)
                ChoiceChip(
                  label: Text(source.label),
                  selected: _source == source,
                  onSelected: (_) => setState(() {
                    _source = source;
                    if (source == _Source.offstation &&
                        _interval < offstationMinIntervalMinutes) {
                      _interval = offstationMinIntervalMinutes;
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_source == _Source.google) const _GoogleSteps(),
          if (_source == _Source.ical)
            const Text(
              'Cole o link do arquivo .ics que a agenda publica. Serve para qualquer sistema que entregue um calendário nesse formato.',
            ),
          if (_source == _Source.elementar) const _ElementarSteps(),
          if (_source == _Source.offstation) const _OffstationSteps(),
          const SizedBox(height: 12),
          if (_source == _Source.offstation) ...[
            TextField(
              key: PartnerKeys.calendarOffstationName,
              controller: _fantasy,
              decoration: const InputDecoration(
                labelText: 'Nome da casa na Offstation',
                hintText: 'puzzle-room-curitiba',
                helperText: 'O trecho do endereço, em letras minúsculas.',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: PartnerKeys.calendarOffstationPk,
              controller: _pk,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Código da sala',
                hintText: '9',
                helperText: 'O pkAdventure dessa sala. A busca espera no mínimo 15 minutos.',
              ),
            ),
          ] else if (_source == _Source.elementar) ...[
            TextField(
              controller: _project,
              decoration: const InputDecoration(
                labelText: 'Projeto do Firebase',
                hintText: 'nome-do-projeto',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _roomKey,
              decoration: const InputDecoration(
                labelText: 'Chave da sala',
                hintText: 'projeto-arquivado',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _apiKey,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Chave web do Firebase',
                helperText: 'Fica guardada e não volta para a tela.',
              ),
            ),
          ] else
            TextField(
              key: PartnerKeys.calendarFeedField,
              controller: _url,
              decoration: InputDecoration(
                labelText: _source == _Source.google
                    ? 'Endereço secreto iCal'
                    : 'Link do calendário',
                helperText: link?.hasSecret == true
                    ? 'Já há um endereço guardado. Cole outro só para trocar.'
                    : 'https://',
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Menu<int>(
                label: 'Buscar de novo a cada',
                value: _interval,
                items: _source == _Source.offstation
                    ? const [15, 30, 60, 180, 1440]
                    : const [5, 15, 30, 60, 180, 1440],
                caption: (value) => value == 1440 ? '24 h' : '$value min',
                onChanged: (value) => setState(() => _interval = value),
              ),
              _Menu<int>(
                label: 'Olhar os próximos',
                value: _horizon,
                items: const [30, 90, 180],
                caption: (value) => '$value dias',
                onChanged: (value) => setState(() => _horizon = value),
              ),
            ],
          ),
          if (_source != _Source.offstation)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Switch(
                  value: _allDay,
                  onChanged: (value) => setState(() => _allDay = value),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Bloquear o dia inteiro'),
                        SizedBox(height: 2),
                        Text(
                          'Desligado, aniversário e feriado marcados o dia todo não tiram a grade. Ligue se a casa fecha o dia assim.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                key: PartnerKeys.calendarUrlError,
                style: TextStyle(color: scheme.error),
              ),
            ),
          if (link != null) _StatusLine(link: link),
          const SizedBox(height: 8),
          FilledButton(
            key: PartnerKeys.calendarConnectSubmit,
            onPressed: _busy || _rooms.isEmpty ? null : _submit,
            child: Text(_busy ? 'Guardando…' : 'Conectar esta sala'),
          ),
          if (link != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  key: PartnerKeys.calendarSyncNow,
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            await widget.onSync(link.id);
                          } on Object catch (error) {
                            if (mounted) {
                              setState(() => _error = calendarSyncError(error));
                            }
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                  child: const Text('Buscar agora'),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          await widget.onDisconnect(link.id);
                          if (!mounted) return;
                          setState(() {
                            _rooms = [
                              for (final item in _rooms)
                                if (item.id == _roomId)
                                  CalendarRoomChoice(
                                    id: item.id,
                                    name: item.name,
                                    durationMinutes: item.durationMinutes,
                                    accent: item.accent,
                                  )
                                else
                                  item,
                            ];
                          });
                        },
                  child: const Text('Desligar'),
                ),
              ],
            ),
            if (link.upcoming.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Próximos horários que somem no EscapeMatch',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final span in link.upcoming) _BusyChip(span: span),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _exportCard(RoomCalendarLink? link) {
    final scheme = Theme.of(context).colorScheme;
    final url = link?.exportUrl;
    return _Panel(
      title: 'Levar as reservas do EscapeMatch',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'No Google Agenda: Outros calendários, depois Do URL. Cole o link desta sala. As reservas feitas aqui aparecem lá, com a sala e o horário, sem nome de jogador.',
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 12),
          if (url == null)
            Text(
              link?.hasExport == true
                  ? 'O link já foi gerado e não fica guardado em texto. Gere outro só se o anterior vazou: o antigo para de funcionar.'
                  : 'O link aparece uma vez, ao conectar a sala.',
              style: TextStyle(height: 1.4, color: scheme.onSurface),
            )
          else
            Container(
              key: PartnerKeys.calendarExportLink,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(url, style: const TextStyle(height: 1.35)),
            ),
          const SizedBox(height: 8),
          if (url != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: url));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link copiado.')),
                  );
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copiar link'),
              ),
            ),
          if (link != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          final fresh = await widget.onRotate(link.id);
                          if (!mounted) return;
                          setState(() {
                            _rooms = [
                              for (final item in _rooms)
                                if (item.id == link.roomId && item.link != null)
                                  CalendarRoomChoice(
                                    id: item.id,
                                    name: item.name,
                                    durationMinutes: item.durationMinutes,
                                    accent: item.accent,
                                    link: item.link!.copyWith(
                                      exportUrl: fresh,
                                      hasExport: true,
                                    ),
                                  )
                                else
                                  item,
                            ];
                            _busy = false;
                          });
                        } on Object catch (error) {
                          if (!mounted) return;
                          setState(() {
                            _busy = false;
                            _error = calendarSyncError(error);
                          });
                        }
                      },
                child: const Text('Gerar outro link'),
              ),
            ),
        ],
      ),
    );
  }
}

enum _Source {
  google('Google Agenda'),
  ical('Link iCal'),
  elementar('Firebase'),
  offstation('Offstation');

  const _Source(this.label);
  final String label;
}

class _Lead extends StatelessWidget {
  const _Lead({required this.houseName});

  final String houseName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(color: scheme.primary, child: const SizedBox(width: 4)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      houseName,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'A casa segue no sistema de sempre.',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800, height: 1.2),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'O EscapeMatch só espelha a ocupação, para a demonstração não vender o mesmo horário duas vezes.',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _Fact('Ocupado lá, some aqui'),
                        _Fact('Reservado aqui, sai no link da sala'),
                        _Fact('Reserva paga não é cancelada sozinha'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          text,
          style: TextStyle(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

class _GoogleSteps extends StatelessWidget {
  const _GoogleSteps();

  @override
  Widget build(BuildContext context) {
    const steps = [
      'No computador, abra o Google Agenda da sala.',
      'Configurações e compartilhamento dessa agenda.',
      'Em Integrar agenda, copie o Endereço secreto no formato iCal.',
      'Cole abaixo. Quem tem esse endereço lê a agenda: não encaminhe.',
    ];
    return Column(
      children: [
        for (var index = 0; index < steps.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StepNo(index + 1),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    steps[index],
                    style: const TextStyle(height: 1.35),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _OffstationSteps extends StatelessWidget {
  const _OffstationSteps();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Para a casa que agenda na Offstation. O EscapeMatch lê os horários livres e ocupados. Não envia reserva de volta e não publica uma sala nova que aparecer lá. Se a casa desligar ou trocar essa agenda, o horário que ela abriu sai da vitrine, menos o que já tem reserva.',
      style: TextStyle(height: 1.4),
    );
  }
}

class _ElementarSteps extends StatelessWidget {
  const _ElementarSteps();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Para a agenda em Firebase cuja coleção pública se chama slots. O EscapeMatch lê só sala, data e hora. Não grava reserva lá e não guarda o nome de quem reservou.',
      style: TextStyle(height: 1.4),
    );
  }
}

class _StepNo extends StatelessWidget {
  const _StepNo(this.number);

  final int number;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: Text(
        '$number',
        style: TextStyle(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.link});

  final RoomCalendarLink link;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final when = link.lastSyncedAt;
    final text = when == null
        ? 'Ainda não buscamos esta agenda. O relógio do servidor olha a cada 5 minutos e respeita o intervalo desta sala.'
        : 'Última busca ${RegionTime.current.hourMinute(when)}. ${link.busyCount} horários ocupados à frente.';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
      ),
    );
  }
}

class _BusyChip extends StatelessWidget {
  const _BusyChip({required this.span});

  final CalendarBusySpan span;

  @override
  Widget build(BuildContext context) {
    final clock = RegionTime.current;
    final start = clock.wallClock(span.startsAt);
    final label =
        '${start.day.toString().padLeft(2, '0')}/${start.month.toString().padLeft(2, '0')} · ${clock.hourMinute(span.startsAt)}–${clock.hourMinute(span.endsAt)}';
    return Chip(label: Text(label), visualDensity: VisualDensity.compact);
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, this.warn = false});

  final String text;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = warn
        ? scheme.tertiaryContainer
        : scheme.surfaceContainerLow;
    final foreground = warn ? scheme.onTertiaryContainer : scheme.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(text, style: TextStyle(color: foreground, height: 1.4)),
      ),
    );
  }
}

class _Menu<T> extends StatelessWidget {
  const _Menu({
    required this.label,
    required this.value,
    required this.items,
    required this.caption,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T value) caption;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        const SizedBox(width: 8),
        DropdownButton<T>(
          value: value,
          items: [
            for (final item in items)
              DropdownMenuItem(value: item, child: Text(caption(item))),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ],
    );
  }
}

class _PlatformNotes extends StatelessWidget {
  const _PlatformNotes();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const notes = [
      (
        'Wix Bookings',
        'Ligue a sincronização do Wix com o Google Agenda e cole aqui o endereço secreto iCal. Não há API pública sem o aplicativo OAuth deles.',
      ),
      (
        'Offstation',
        'Escolha Offstation, o nome da casa e o código da sala. A busca espera no mínimo 15 minutos. Reserva paga no EscapeMatch ainda não volta para a Offstation.',
      ),
      (
        'Site próprio',
        'Sem um calendário publicado, não há o que ler. A casa marca os ocupados num Google Agenda e cola o endereço secreto.',
      ),
      (
        'WhatsApp',
        'Não tem agenda. O caminho é o mesmo: um Google Agenda da sala, atualizado por quem confirma a mensagem.',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Se a casa usa outro sistema',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        for (final note in notes)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 132,
                  child: Text(
                    note.$1,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: Text(
                    note.$2,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
