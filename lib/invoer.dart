part of 'main.dart';

List<TextInputFormatter> get _mlFormat => [
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(4),
];

extension Invoer on _HomeState {
  Future<void> saveMilk() async {
    if (savingMilk) return;
    final value = int.tryParse(quickMilk.text) ?? 0;
    if (value < 1) {
      warning('Vul de gedronken hoeveelheid in ml in.');
      return;
    }
    final entry = Entry(Kind.milk, DateTime.now(), ml: value);
    updateView(() => savingMilk = true);
    try {
      await change(() => log.entries.add(entry));
      if (!mounted || !log.entries.any((e) => e.uid == entry.uid)) return;
      quickMilk.clear();
      FocusScope.of(context).unfocus();
      warning('$value ml gedronken om ${clock(entry.at)}');
    } finally {
      if (mounted) updateView(() => savingMilk = false);
    }
  }

  Widget quickEntry() {
    final feeds = log.entries.where((e) => e.kind == Kind.milk).toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    final recent = feeds.map((e) => e.ml).toSet().take(3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: quickMilk,
                enabled: !savingMilk,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: _mlFormat,
                decoration: const InputDecoration(
                  labelText: 'Gedronken',
                  suffixText: 'ml',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => saveMilk(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 54),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onPressed: savingMilk ? null : saveMilk,
              child: const Text('Nu opslaan'),
            ),
          ],
        ),
        if (recent.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              for (final ml in recent)
                ActionChip(
                  label: Text('$ml ml'),
                  onPressed: savingMilk
                      ? null
                      : () {
                          quickMilk.text = '$ml';
                          quickMilk.selection = TextSelection.collapsed(
                            offset: quickMilk.text.length,
                          );
                        },
                ),
            ],
          ),
      ],
    );
  }

  Future<void> earlierTimer(bool sleep) async {
    final original = sleep ? log.asleep! : log.made!;
    final originalSip = log.sip;
    final sip = await sheet<bool>(
      sleep ? 'Begin van slaap' : 'Fles eerder gestart',
      [
        Text(
          sleep
              ? 'Hoe laat is ze in slaap gevallen?'
              : 'Vervroeg de bereiding of voeg de eerste slok toe. De weggooitijd kan alleen eerder worden.',
        ),
        if (!sleep && originalSip == null)
          ListTile(
            leading: const Icon(Icons.water_drop_outlined),
            title: const Text('Eerste slok eerder'),
            onTap: () => Navigator.pop(context, true),
          ),
        ListTile(
          leading: const Icon(Icons.schedule),
          title: Text(sleep ? 'Eerder in slaap' : 'Eerder gemaakt'),
          onTap: () => Navigator.pop(context, false),
        ),
      ],
    );
    if (!mounted || sip == null) return;
    final result = sip ? DateTime.now() : original;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(result),
      initialEntryMode: TimePickerEntryMode.input,
      helpText: sip
          ? 'Eerste slok'
          : sleep
          ? 'Begin van slaap'
          : 'Fles gemaakt',
    );
    if (!mounted || t == null) return;
    var at = DateTime(result.year, result.month, result.day, t.hour, t.minute);
    if (at.isAfter(result)) {
      at = DateTime(
        result.year,
        result.month,
        result.day - 1,
        t.hour,
        t.minute,
      );
      if (!await confirm(
        'Vorige dag?',
        '${date(at)} om ${clock(at)}',
        'Vorige dag gebruiken',
      ))
        return;
    }
    if (!mounted) return;
    if ((sleep ? log.asleep : log.made) != original ||
        (!sleep && log.sip != originalSip)) {
      warning('De timer is gewijzigd. Controleer de nieuwe tijd.');
      return;
    }
    if (sleep &&
        log.entries.any((e) => e.kind == Kind.sleep && e.end!.isAfter(at))) {
      warning('Deze slaap overlapt met een andere slaapperiode.');
      return;
    }
    if (sip && at.isBefore(original)) {
      if (original.difference(at).inSeconds < 60) {
        at = original;
      } else {
        warning('Pas eerst de bereidingstijd aan.');
        return;
      }
    }
    change(() {
      if (sleep) {
        log.asleep = at;
      } else if (sip) {
        log.sip = at;
      } else {
        log.made = at;
      }
    });
  }

  Future<void> past(DateTime d) async {
    if (savingMilk) return;
    FocusScope.of(context).unfocus();
    final initial = tab == 0 ? quickMilk.text : '';
    await sheet<void>('Achteraf invullen', [
      _PastEntry(
        date: d,
        draft: initial,
        guest: family.guest,
        save: (entry) async {
          if (family.linked && (busy || offline))
            return 'Geen verbinding of nog bezig met synchroniseren. Probeer opnieuw.';
          if (entry.kind == Kind.sleep && log.overlaps(entry.at, entry.end!)) {
            return 'Deze slaap overlapt met een andere slaapperiode.';
          }
          await change(() => log.entries.add(entry));
          if (!mounted || !log.entries.any((e) => e.uid == entry.uid)) {
            return 'Opslaan niet bevestigd. Controleer het dagboek voor je opnieuw probeert.';
          }
          if (entry.kind == Kind.milk && initial.isNotEmpty) quickMilk.clear();
          if (tab == 1) updateView(() => history = day(entry.at));
          final label = entry.kind == Kind.milk
              ? '${entry.ml} ml'
              : names[entry.kind.index];
          warning('$label • ${date(entry.at)} om ${clock(entry.at)}');
          return null;
        },
      ),
    ]);
  }
}

class _PastEntry extends StatefulWidget {
  final DateTime date;
  final String draft;
  final bool guest;
  final Future<String?> Function(Entry) save;
  const _PastEntry({
    required this.date,
    required this.draft,
    required this.guest,
    required this.save,
  });
  @override
  State<_PastEntry> createState() => _PastEntryState();
}

class _PastEntryState extends State<_PastEntry> {
  Kind kind = Kind.milk;
  late final amount = TextEditingController(text: widget.draft);
  late DateTime at;
  late DateTime end;
  DateTime? made;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final t = DateTime.now();
    end = DateTime(
      widget.date.year,
      widget.date.month,
      widget.date.day,
      t.hour,
      t.minute,
    );
    at = end;
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  void update(VoidCallback edit) {
    if (!mounted || saving) return;
    setState(() {
      error = null;
      edit();
    });
  }

  void moveStart(DateTime value) {
    at = value;
  }

  Widget moment(String label, DateTime value, ValueChanged<DateTime> apply) {
    final today = day(DateTime.now());
    final dayLabel = day(value) == today
        ? 'Vandaag'
        : day(value) == shift(today, -1)
        ? 'Gisteren'
        : date(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined, size: 17),
                label: Text(dayLabel),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: day(value).isAfter(today) ? today : value,
                    firstDate: DateTime(1900),
                    lastDate: today,
                    helpText: label,
                  );
                  if (picked != null)
                    update(
                      () => apply(
                        DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          value.hour,
                          value.minute,
                        ),
                      ),
                    );
                },
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule, size: 17),
              label: Text(clock(value)),
              onPressed: () async {
                final time = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(value),
                  helpText: label,
                  initialEntryMode: TimePickerEntryMode.input,
                );
                if (time != null)
                  update(
                    () => apply(
                      DateTime(
                        value.year,
                        value.month,
                        value.day,
                        time.hour,
                        time.minute,
                      ),
                    ),
                  );
              },
            ),
          ],
        ),
      ],
    );
  }

  Future<void> submit() async {
    if (saving) return;
    final now = DateTime.now();
    final ml = kind == Kind.milk ? int.tryParse(amount.text) ?? 0 : 0;
    final sleep = kind == Kind.sleep;
    final preparation = kind == Kind.milk || kind == Kind.discarded
        ? made
        : null;
    String? problem;
    if (kind == Kind.milk && ml < 1) {
      problem = 'Vul de gedronken hoeveelheid in ml in.';
    } else if (at.isAfter(now) || (sleep && end.isAfter(now))) {
      problem = 'Kies een tijdstip in het verleden.';
    } else if (sleep && !end.isAfter(at)) {
      problem = 'Wakker moet na de begintijd liggen. Controleer ook de datum.';
    } else if (preparation != null && preparation.isAfter(at)) {
      problem = 'De fles moet vóór of op het gekozen tijdstip gemaakt zijn.';
    }
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    setState(() => saving = true);
    final result = await widget.save(
      Entry(kind, at, ml: ml, end: sleep ? end : null, made: preparation),
    );
    if (!mounted) return;
    if (result == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = false;
      error = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sleep = kind == Kind.sleep;
    return AbsorbPointer(
      absorbing: saving,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.guest)
            Wrap(
              spacing: 6,
              children: [
                for (final k in Kind.values)
                  ChoiceChip(
                    showCheckmark: false,
                    selected: kind == k,
                    label: Text(k == Kind.milk ? 'Melk' : names[k.index]),
                    onSelected: (_) => update(() {
                      if (k == kind) return;
                      if (k == Kind.sleep) end = at;
                      kind = k;
                      made = null;
                    }),
                  ),
              ],
            ),
          gap,
          if (kind == Kind.milk) ...[
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              inputFormatters: _mlFormat,
              decoration: const InputDecoration(
                labelText: 'Gedronken melk',
                suffixText: 'ml',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => submit(),
            ),
            gap,
          ],
          moment(
            sleep
                ? 'In slaap'
                : kind == Kind.milk
                ? 'Gedronken / eerste slok'
                : 'Tijdstip',
            at,
            moveStart,
          ),
          Wrap(
            spacing: 6,
            children: [
              if (day(at) == day(DateTime.now()))
                for (final m in [15, 30, 60])
                  ActionChip(
                    label: Text('$m min terug'),
                    onPressed: () => update(() {
                      final t = DateTime.now().subtract(Duration(minutes: m));
                      at = DateTime(t.year, t.month, t.day, t.hour, t.minute);
                    }),
                  ),
            ],
          ),
          if (sleep) moment('Wakker', end, (v) => end = v),
          if (kind == Kind.milk || kind == Kind.discarded) ...[
            if (made == null)
              TextButton.icon(
                onPressed: () => update(() => made = at),
                icon: const Icon(Icons.add),
                label: const Text('Bereidingstijd toevoegen'),
              )
            else ...[
              moment('Fles gemaakt', made!, (v) => made = v),
              TextButton(
                onPressed: () => update(() => made = null),
                child: const Text('Bereidingstijd weglaten'),
              ),
            ],
          ],
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            onPressed: saving ? null : submit,
            child: Text(saving ? 'Bezig…' : 'Opslaan'),
          ),
        ],
      ),
    );
  }
}
