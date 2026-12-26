part of 'main.dart';

class _Volume extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  final List<int> recent;
  const _Volume({
    required this.value,
    required this.onChanged,
    this.recent = const [],
  });

  @override
  Widget build(BuildContext context) {
    final presets = {...recent, 60, 90, 120, 150}.take(4).toList()..sort();
    return Column(
      children: [
        Row(
          children: [
            for (final v in presets)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: ChoiceChip(
                    label: Text('$v'),
                    showCheckmark: false,
                    selected: value == v,
                    labelPadding: EdgeInsets.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    onSelected: (_) => onChanged(v),
                  ),
                ),
              ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton.filledTonal(
              tooltip: '5 ml minder',
              onPressed: value > 0
                  ? () => onChanged((value - 5).clamp(0, 9999))
                  : null,
              icon: const Icon(Icons.remove),
            ),
            TextButton(
              onPressed: value > 0 ? () => onChanged(0) : null,
              child: title(value == 0 ? '— ml' : '$value ml', 25),
            ),
            IconButton.filledTonal(
              tooltip: '5 ml meer',
              onPressed: () => onChanged((value + 5).clamp(0, 9999)),
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        Row(
          children: [
            for (final step in [-30, -10, -1, 1, 10, 30])
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: value + step >= 0 && value + step <= 9999
                      ? () => onChanged(value + step)
                      : null,
                  child: Text(step > 0 ? '+$step' : '$step'),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

extension EntryTabs on _HomeState {
  Future<void> chooseMoment(int index, bool calendar) async {
    final t = DateTime.now();
    final selected = moments[index] ?? t;
    DateTime at;
    if (calendar) {
      final d = await showDatePicker(
        context: context,
        initialDate: selected,
        firstDate: DateTime(1900),
        lastDate: t,
        initialEntryMode: DatePickerEntryMode.calendarOnly,
      );
      if (d == null || !mounted) return;
      at = DateTime(d.year, d.month, d.day, selected.hour, selected.minute);
    } else {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(selected),
        initialEntryMode: TimePickerEntryMode.dialOnly,
        helpText: 'Kies het tijdstip',
      );
      if (time == null || !mounted) return;
      at = DateTime(
        selected.year,
        selected.month,
        selected.day,
        time.hour,
        time.minute,
      );
    }
    if (at.isAfter(DateTime.now())) {
      if (!await confirm(
            'Bedoel je gisteren?',
            'Vandaag ligt ${clock(at)} nog in de toekomst.',
            'Gisteren om ${clock(at)}',
          ) ||
          !mounted)
        return;
      at = DateTime(at.year, at.month, at.day - 1, at.hour, at.minute);
    }
    updateView(() => moments[index] = at);
  }

  Widget timeControls(int index) {
    final at = moments[index] ?? now;
    final today = day(now);
    final label = day(at) == today
        ? 'Vandaag'
        : day(at) == shift(today, -1)
        ? 'Gisteren'
        : '${at.day}/${at.month}/${at.year}';
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: () => chooseMoment(index, true),
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(label),
              ),
            ),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => chooseMoment(index, false),
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(clock(at)),
              ),
            ),
          ],
        ),
        Row(
          children: [
            for (final minutes in [0, 15, 30, 60])
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => updateView(() {
                    moments[index] = minutes == 0
                        ? null
                        : DateTime.now().subtract(Duration(minutes: minutes));
                  }),
                  child: Text(minutes == 0 ? 'Nu' : '−$minutes min'),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> register({bool picked = false}) async {
    if (savingMilk) return;
    final index = inputTab;
    final draft = drafts[index], k = _types[index];
    final error = draft.validate(k);
    if (error != null) {
      warning(error);
      return;
    }
    final info = draft.data(k, waking: log.asleep != null);
    FocusScope.of(context).unfocus();
    final t = DateTime.now();
    var at = moments[index] ?? t;
    final ml = milkDraft;
    final made = log.made;
    final sip = log.sip;
    final asleep = log.asleep;
    if (index == 0) {
      if (ml < 1) {
        warning('Kies eerst het aantal ml.');
        return;
      }
      if (picked && made != null) return;
      if (!picked && sip != null) at = sip;
      if (made != null && sip == null && log.expired(t) && moments[0] == null) {
        warning(
          'De fles is verlopen. Kies de tijd waarop ze eerder heeft gedronken.',
        );
        return;
      }
      if (made != null && at.isBefore(made)) {
        if (clock(at) == clock(made) && day(at) == day(made)) {
          at = made;
        } else {
          warning('Gegeven ligt vóór gepakt. Kies een later tijdstip.');
          return;
        }
      }
      if (!picked && log.pickedMl != null && ml > log.pickedMl!) {
        warning(
          'Er is maar ${log.pickedMl} ml gepakt. Controleer de hoeveelheid.',
        );
        return;
      }
    }
    if (index == 2) {
      if (asleep != null && !at.isAfter(asleep)) {
        warning('Kies een wektijd na het inslapen.');
        return;
      }
      if (asleep == null &&
          log.entries.any((e) => e.kind == Kind.sleep && e.end!.isAfter(at))) {
        warning('Deze tijd overlapt met een andere slaapperiode.');
        return;
      }
    }
    if (at.isAfter(DateTime.now())) {
      warning('Kies een tijdstip in het verleden.');
      return;
    }
    if (family.linked && (busy || offline)) {
      warning('Wacht op verbinding en probeer opnieuw.');
      return;
    }
    updateView(() => savingMilk = true);
    Entry? entry;
    try {
      await change(() {
        if (index == 0 && picked) {
          log.bottleNote = info['note'];
          log.made = at;
          log.pickedMl = ml;
          log.sip = null;
        } else if (index == 2 && asleep == null) {
          log.sleepType = info['type'];
          log.sleepNote = info['note'];
          log.asleep = at;
        } else {
          if (index == 0) {
            if (made != null) {
              log.finish(ml, sip == null ? at : now, info);
              entry = log.entries.last;
              return;
            }
            entry = Entry(Kind.milk, at, ml: ml, info: info);
          } else if (index == 2) {
            log.wake(at, info);
            entry = log.entries.last;
            return;
          } else {
            entry = Entry(draft.resolve(k), at, info: info);
          }
          log.entries.add(entry!);
        }
      });
      if (!mounted) return;
      final ok = entry != null
          ? log.entries.any((e) => e.uid == entry!.uid)
          : picked
          ? log.made == at
          : log.asleep == at;
      if (!ok) return;
      updateView(() {
        drafts[index] = _Draft();
        moments[index] = null;
        if (index == 0) milkDraft = 0;
      });
      final label = index == 0
          ? '$ml ml ${picked ? "gepakt" : "gegeven"}'
          : index != 2
          ? _titleFor(entry!)
          : asleep == null
          ? 'In slaap'
          : 'Wakker';
      warning('$label om ${clock(at)}');
    } finally {
      if (mounted) updateView(() => savingMilk = false);
    }
  }

  Widget entryTabs() {
    final feeds = log.entries.where((e) => e.kind == Kind.milk).toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    final open = log.made != null;
    final latest = feeds.firstOrNull;
    return AbsorbPointer(
      absorbing: savingMilk,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (latest != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Text(
                'Laatste melk · ${latest.ml} ml om ${clock(latest.at)}${day(latest.at) == day(now) ? "" : " · ${latest.at.day}/${latest.at.month}"}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          if (log.asleep != null && inputTab != 2)
            Text('Slaapt sinds ${clock(log.asleep!)}'),
          const SizedBox(height: 8),
          for (final row in [
            [0, 1, 2],
            [3, 4],
          ])
            Row(
              children: [
                for (final i in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: i == inputTab ? green : null,
                          foregroundColor: i == inputTab ? Colors.white : null,
                        ),
                        onPressed: () => updateView(() => inputTab = i),
                        child: Text(_labels[i]),
                      ),
                    ),
                  ),
              ],
            ),
          if (savingMilk) const LinearProgressIndicator(),
          if (open) ...[
            const SizedBox(height: 8),
            Material(
              color: tone(log.expired(now) ? const Color(0xffffd6ce) : mint),
              borderRadius: BorderRadius.circular(14),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                title: Text(
                  'Gepakt${log.pickedMl == null ? "" : " · ${log.pickedMl} ml"} om ${clock(log.made!)}',
                ),
                subtitle: Text(
                  log.expired(now)
                      ? 'Nu weggooien • tijd verstreken'
                      : 'Uiterlijk weg om ${clock(log.deadline)} · geef direct',
                ),
                children: [active(compact: true)],
              ),
            ),
          ],
          if (inputTab == 0) ...[
            _Volume(
              value: milkDraft,
              onChanged: (v) => updateView(() => milkDraft = v),
              recent: [
                if (log.pickedMl != null) log.pickedMl!,
                ...feeds.map((e) => e.ml).toSet().take(2),
              ],
            ),
            if (log.sip == null)
              timeControls(0)
            else
              Text(
                'Eerste slok om ${clock(log.sip!)}',
                textAlign: TextAlign.center,
              ),
            Row(
              children: [
                if (!open) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => register(picked: true),
                      child: const Text('Gepakt'),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: () => register(),
                    child: Text(
                      open && log.expired(now) ? 'Eerder gegeven' : 'Gegeven',
                    ),
                  ),
                ),
              ],
            ),
            _Fields(drafts[0], Kind.milk),
            if (log.bottleNote != null) Text(log.bottleNote!),
            const SizedBox(height: 6),
            Text(
              open
                  ? 'Vul in wat ze dronk. Gooi restjes direct weg.'
                  : 'Gepakt is optioneel. Alleen gegeven melk telt mee.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (open && log.sip == null && !log.expired(now))
              TextButton(
                onPressed: () {
                  if (log.made != null && !log.expired(DateTime.now()))
                    change(() => log.sip = now);
                },
                child: const Text('Eerste slok nu'),
              ),
          ] else if (inputTab != 2) ...[
            if (inputTab == 4)
              for (final e
                  in (log.entries.where((e) => e.kind == Kind.medicine).toList()
                        ..sort((a, b) => b.at.compareTo(a.at)))
                      .take(1))
                Text(
                  'Laatst geregistreerd op ${date(e.at)} om ${clock(e.at)}\n${e.description}',
                ),
            _Fields(drafts[inputTab], _types[inputTab]),
            timeControls(inputTab),
            FilledButton(
              onPressed: () => register(),
              child: Text(switch (inputTab) {
                1 => 'Luier opslaan',
                3 => 'Hapje opslaan',
                _ => 'Medicijn opslaan',
              }),
            ),
          ] else ...[
            if (log.asleep != null) ...[
              if (log.sleepType != null) Text(log.sleepType!),
              if (log.sleepNote != null) Text(log.sleepNote!),
            ],
            _Fields(drafts[2], Kind.sleep, waking: log.asleep != null),
            if (log.asleep != null)
              TextButton.icon(
                onPressed: () => earlierTimer(true),
                icon: const Icon(Icons.edit_outlined),
                label: Text(
                  'Slaapt sinds ${clock(log.asleep!)} · ${length(now.difference(log.asleep!))}',
                ),
              ),
            timeControls(2),
            FilledButton.icon(
              onPressed: () => register(),
              icon: const Icon(Icons.bedtime_outlined),
              label: Text(log.asleep == null ? 'In slaap' : 'Wakker'),
            ),
          ],
          if (!family.guest)
            TextButton.icon(
              onPressed: () => past(day(DateTime.now())),
              icon: const Icon(Icons.history),
              label: const Text('Achteraf invullen'),
            ),
        ],
      ),
    );
  }
}
