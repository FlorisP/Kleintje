part of 'main.dart';

extension Tools on _HomeState {
  Future<void> remote(Future<void> Function() task) async {
    if (busy) {
      warning('Even wachten op synchronisatie.');
      return;
    }
    busy = true;
    try {
      await task();
    } catch (e) {
      if (mounted)
        warning(
          e is String ? e : 'Server onbereikbaar. Controleer je verbinding.',
        );
    } finally {
      busy = false;
    }
  }

  Future<void> refresh({String? data}) async {
    if (!family.linked || busy) return;
    await remote(() async {
      try {
        final result = await family.call(
          data == null ? 'read' : 'write',
          body: data == null
              ? (family.cloud != null && !offline
                    ? {'revision': family.revision}
                    : null)
              : {'log': jsonDecode(data), 'revision': family.revision},
        );
        if (!mounted) return;
        if (result['unchanged'] == true) return;
        if (result['revision'] != family.revision || offline) {
          cloudError = null;
          updateView(() {
            family.role = result['role'];
            family.revision = result['revision'];
            if (family.guest)
              family.until = DateTime.fromMillisecondsSinceEpoch(
                result['expiry'] * 1000,
              );
            log = Log.read(jsonEncode(result['log']));
            offline = false;
            now = DateTime.now();
          });
          planAlert();
        }
      } catch (e) {
        if (!mounted) return;
        if (e == 'Toegang verlopen of code ongeldig.') {
          await local();
          warning('Toegang beëindigd. Je ziet nu je lokale dagboek.');
          return;
        }
        cloudError = e is String ? e : null;
        if (!offline) updateView(() => offline = true);
        if (data != null)
          warning(
            e is String
                ? e
                : 'Opslaan onzeker. Controleer het dagboek na opnieuw verbinden.',
          );
      }
    });
  }

  Future<void> local() async {
    await store.remove('family');
    if (family.cloud != null) {
      family.cloud!.client.close();
      await Cloud.clear();
    }
    cloudError = null;
    final source = await store.getString('reintje1');
    if (!mounted) return;
    updateView(() {
      family = Family()..server = family.server;
      offline = false;
      history = null;
      tab = 0;
      log = source == null ? Log() : Log.read(source);
    });
    if (alertsOn) {
      planAlert(force: true);
    } else {
      planAlert();
    }
  }

  Future<void> connect(String? code) async {
    await remote(() async {
      final result = await family.call(
        code == null ? 'create' : 'join',
        token: code,
        body: code == null ? {'log': jsonDecode(log.save())} : null,
      );
      await store.setString('family', result['key']);
      if (!mounted) return;
      updateView(() {
        family.key = result['key'];
        offline = true;
        log = Log();
        history = null;
        tab = 0;
      });
    });
    await refresh();
  }

  Future<void> sharing() async {
    if (direct) {
      if (paired) {
        await pairMenu();
      } else {
        await startCloud();
      }
      return;
    }
    if (!family.linked) {
      final choice = await sheet<String>('Samen zorgen', [
        const Text(
          'Delen is optioneel. Een nieuw gezin kopieert je lokale dagboek naar de gezinsserver. Iedereen met een geldige code kan aansluiten. Deel die alleen privé. Je lokale dagboek blijft apart bewaard.',
        ),
        gap,
        if (family.server.isNotEmpty) ...[
          Text('Verbonden met ${family.server}'),
          TextButton(
            onPressed: () => Navigator.pop(context, 'reset'),
            child: const Text('Terug naar telefoonkoppeling'),
          ),
        ] else
          const Text(
            'Deze privépreview vereist ook toegang tot dezelfde server. Gebruik hier alleen testgegevens.',
          ),
        gap,
        FilledButton(
          onPressed: () => Navigator.pop(context, 'create'),
          child: const Text('Gezin starten'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, 'join'),
          child: const Text('Ik heb een code'),
        ),
      ]);
      if (choice == 'reset') {
        await store.remove('tailServer');
        if (mounted) updateView(() => family = Family());
        return;
      }
      if (choice == 'create') await connect(null);
      if (choice == 'join') {
        final code = await input('Aansluiten', 'Eenmalige gezinscode', '');
        if (code != null && code.trim().isNotEmpty) await connect(code.trim());
      }
      return;
    }
    final action = await sheet<String>('Samen zorgen', [
      Text(
        family.guest
            ? 'Oppas tot ${clock(family.until!)} op ${date(family.until!)}. Je ziet registraties vanaf 24 uur voor de koppeling.'
            : 'Dit dagboek wordt via de gezinsserver gedeeld. Bewaar dit apparaat als je beheerder bent.',
      ),
      gap,
      if (family.owner) ...[
        option(
          'Ouder uitnodigen',
          'Registreren, wijzigen en rapporten openen',
          'parent',
        ),
        option(
          'Oppas uitnodigen',
          '12 uur recente gegevens bekijken en aanvullen',
          'guest',
        ),
        option(
          'Toegang intrekken',
          'Alle andere apparaten en open codes',
          'revoke',
        ),
        option(
          'Gezin opheffen',
          'Gedeeld dagboek en codes verwijderen',
          'delete',
        ),
      ] else
        option(
          'Verbinding verbreken',
          'Terug naar je eigen lokale dagboek',
          'leave',
        ),
    ]);
    if (action == null) return;
    if (['parent', 'guest'].contains(action)) {
      await remote(() async {
        final result = await family.call('invite', body: {'role': action});
        if (!mounted) return;
        if (family.cloud != null) {
          await inviteQr(result['code']);
          return;
        }
        await sheet<void>('Eenmalige code', [
          const Text(
            'Geldig voor 15 minuten. Kies op het andere apparaat Samen zorgen en daarna Ik heb een code.',
          ),
          gap,
          SelectableText(result['code']),
          gap,
          FilledButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: result['code']));
              Navigator.pop(context);
            },
            child: const Text('Code kopiëren'),
          ),
        ]);
      });
    } else if (await confirm('Bevestigen', switch (action) {
      'delete' =>
        'Alle gedeelde gegevens gaan verloren. Je oorspronkelijke lokale kopie blijft op dit apparaat.',
      'leave' => 'Dit apparaat heeft straks een nieuwe code nodig.',
      _ => 'Alle andere ouders en oppassers verliezen toegang.',
    }, 'Doorgaan')) {
      await remote(() async {
        await family.call(action);
        if (action != 'revoke') {
          await local();
        } else {
          warning('Toegang ingetrokken.');
        }
      });
    }
  }

  ListTile option(String label, String info, String value) => ListTile(
    title: Text(label),
    subtitle: Text(info),
    onTap: () => Navigator.pop(context, value),
  );
  Future<String?> input(String label, String hint, String value) async {
    var text = value;
    return sheet<String>(label, [
      TextFormField(
        initialValue: value,
        decoration: InputDecoration(
          labelText: hint,
          border: const OutlineInputBorder(),
        ),
        minLines: 1,
        maxLines: 4,
        maxLength: 500,
        onChanged: (v) => text = v,
      ),
      gap,
      FilledButton(
        onPressed: () => Navigator.pop(context, text.trim()),
        child: const Text('Opslaan'),
      ),
    ]);
  }

  Future<void> toggleNight() async {
    final value = !night.value;
    night.value = value;
    await store.setString('night', value.toString());
  }

  Future<void> toggleAlerts() async {
    var enabled = false;
    if (!alertsOn) {
      try {
        enabled = await alerts.enable();
      } catch (_) {}
      if (!enabled) {
        warning(
          'Meldingen niet beschikbaar. Controleer je toestemming en browser.',
        );
        return;
      }
    }
    updateView(() => alertsOn = enabled);
    await store.setString('alerts', enabled.toString());
    planAlert(force: true);
  }

  void planAlert({bool force = false}) {
    final at = log.made == null ? null : log.deadline;
    if (at == planned && !force) return;
    planned = at;
    warned = false;
    if (alertsOn || force)
      alertQueue = alertQueue.then((_) async {
        try {
          await alerts.schedule(
            alertsOn &&
                    !(at != null && family.guest && at.isAfter(family.until!))
                ? at
                : null,
          );
        } catch (_) {
          if (mounted)
            warning('Melding plannen mislukt. Houd de timer in de gaten.');
        }
      });
  }

  void checkAlert() {
    if (warned || log.made == null || !log.expired(DateTime.now())) return;
    warned = true;
    if (alertsOn) alerts.show();
    sheet<void>('Fles verlopen', [
      const Text(message),
      gap,
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Begrepen'),
      ),
    ]);
  }

  Future<void> addStock() async {
    final frozen = await sheet<bool>('Waar bewaar je de melk?', [
      for (final v in [false, true])
        ListTile(
          title: Text(v ? 'Vriezer' : 'Koelkast'),
          onTap: () => Navigator.pop(context, v),
        ),
    ]);
    if (frozen == null || !mounted) return;
    final volume = await amount(
      'Afgekolfde melk',
      'Hoeveel ml zit er in deze portie?',
    );
    if (volume == null || !mounted) return;
    final today = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      helpText: 'Datum van kolven',
    );
    if (d == null || !mounted) return;
    final at = await pick(d, 'Tijd van kolven');
    if (at != null) change(() => log.stock.add(Portion(at, volume, frozen)));
  }

  Future<void> portion(Portion p) async {
    final choice = await sheet<String>(
      '${p.ml} ml • ${p.frozen ? "Vriezer" : "Koelkast"}',
      [
        Text('Gekolfd op ${date(p.at)} om ${clock(p.at)}'),
        option(
          'Uit voorraad halen',
          'Alleen de voorraad wordt aangepast.',
          'use',
        ),
        option(
          'Verplaatsen',
          p.frozen ? 'Naar koelkast' : 'Naar vriezer',
          'move',
        ),
        option('Weggooien', 'Hele portie verwijderen', 'remove'),
      ],
    );
    if (choice == null) return;
    int? taken = 0;
    if (choice == 'use') {
      taken = await amount(
        'Uit voorraad',
        'Registreer gedronken melk apart.',
        initial: p.ml,
      );
      if (taken == null) return;
      if (taken > p.ml) {
        warning('Er is maar ${p.ml} ml beschikbaar.');
        return;
      }
    }
    change(() {
      if (!log.stock.remove(p)) return;
      if (choice == 'move') log.stock.add(Portion(p.at, p.ml, !p.frozen));
      if (choice == 'use' && taken! < p.ml)
        log.stock.add(Portion(p.at, p.ml - taken, p.frozen));
    });
  }

  List<Widget> stockPage() {
    final portions = log.stock.toList()..sort((a, b) => a.at.compareTo(b.at));
    return [
      title('Melkvoorraad', 24),
      gap,
      panel(mint, [
        for (final v in [false, true])
          ListTile(
            leading: Icon(v ? Icons.ac_unit : Icons.kitchen_outlined),
            title: Text(v ? 'Vriezer' : 'Koelkast'),
            trailing: title('${log.supply(v)} ml', 17),
          ),
      ]),
      gap,
      FilledButton.icon(
        onPressed: addStock,
        icon: const Icon(Icons.add),
        label: const Text('Portie toevoegen'),
      ),
      gap,
      const Text(
        'Oudste portie eerst. Controleer zelf de bewaartijd en temperatuur. Vries ontdooide melk nooit opnieuw in.',
      ),
      gap,
      for (final p in portions)
        ListTile(
          leading: Icon(p.frozen ? Icons.ac_unit : Icons.kitchen_outlined),
          title: Text('${p.ml} ml • ${p.frozen ? "Vriezer" : "Koelkast"}'),
          subtitle: Text('${date(p.at)} · ${clock(p.at)}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => portion(p),
        ),
    ];
  }

  List<List<String>> rows(int count) {
    return [for (var i = count - 1; i >= 0; i--) daily(shift(now, -i))];
  }

  List<String> daily(DateTime d) {
    final events = log.on(d);
    final sleep = log.slept(d, now);
    if (events.isEmpty && sleep == Duration.zero)
      return ['${d.day}/${d.month}/${d.year}', '-', '-', '-', '-', '-'];
    return [
      '${d.day}/${d.month}/${d.year}',
      '${log.total(d)}',
      '${events.where((e) => e.kind == Kind.milk).length}',
      '${sleep.inHours}:${two(sleep.inMinutes % 60)}',
      '${events.where((e) => [Kind.wet, Kind.both].contains(e.kind)).length}',
      '${events.where((e) => [Kind.dirty, Kind.both].contains(e.kind)).length}',
    ];
  }

  Future<void> report() async {
    final count = await sheet<int>('Consultatiebureau', [
      const Text(
        'Maak een pdf van de registraties tot nu toe. Deel het rapport alleen met mensen die je vertrouwt.',
      ),
      gap,
      for (final n in [7, 14, 30])
        ListTile(
          leading: const Icon(Icons.picture_as_pdf_outlined),
          title: Text('Afgelopen $n dagen'),
          onTap: () => Navigator.pop(context, n),
        ),
    ]);
    if (count == null || !mounted) return;
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        build: (_) => [
          pw.Header(level: 0, text: 'Kleintje  /  Consultatiebureau'),
          pw.Text('Bijgewerkt op ${date(now)} om ${clock(now)}'),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: [
              'Datum',
              'Melk (ml)',
              'Voedingen',
              'Slaap (u:m)',
              'Plas',
              'Poep',
            ],
            data: rows(count),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal100),
            cellStyle: const pw.TextStyle(fontSize: 10),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Alleen ingevoerde gegevens. Een streepje betekent geen registraties. Vandaag is nog niet compleet. Een gemengde luier telt in beide kolommen. Lopende slaap telt mee.',
          ),
        ],
      ),
    );
    try {
      await Printing.sharePdf(
        bytes: await doc.save(),
        filename: 'Kleintje-$count-dagen.pdf',
      );
    } catch (_) {
      warning('Pdf delen mislukt. Probeer een andere browser.');
    }
  }

  String handover() {
    final entries = log.entries.toList()..sort((a, b) => b.at.compareTo(a.at));
    final milk = entries.where((e) => e.kind == Kind.milk).firstOrNull;
    final diaper = entries
        .where(
          (e) => [Kind.wet, Kind.dirty, Kind.both, Kind.dry].contains(e.kind),
        )
        .firstOrNull;
    final nap = entries.where((e) => e.kind == Kind.sleep).firstOrNull;
    String when(DateTime t) => '${t.day}/${t.month} om ${clock(t)}';
    return [
      'Bijgewerkt op ${when(now)}',
      if (log.made != null)
        log.expired(now)
            ? 'Fles verlopen. Gooi nu weg.'
            : 'Fles uiterlijk weg ${when(log.deadline)}. Na de voeding direct weggooien.',
      'Vandaag ${log.total(now)} ml${log.goal > 0 ? " (minimum ${log.goal} ml)" : ""}',
      milk == null
          ? 'Geen voeding geregistreerd'
          : 'Laatste voeding ${milk.ml} ml op ${when(milk.at)}',
      log.asleep != null
          ? 'Slaapt sinds ${when(log.asleep!)}'
          : nap == null
          ? 'Geen slaap geregistreerd'
          : 'Wakker sinds ${when(nap.end!)}',
      diaper == null
          ? 'Geen luier geregistreerd'
          : '${names[diaper.kind.index]} op ${when(diaper.at)}',
      if (diaper != null && diaper.description.isNotEmpty) diaper.description,
      for (final k in [Kind.food, Kind.medicine])
        if (entries.where((e) => e.kind == k).firstOrNull case final e?)
          '${_titleFor(e)} op ${when(e.at)} · ${e.description}',
      if (log.note.isNotEmpty) 'Notitie • ${log.note}',
    ].join('\n');
  }

  List<Widget> carePage() => [
    panel(lilac, [
      title('Overdracht', 23),
      gap,
      Text(handover(), style: const TextStyle(height: 1.55)),
      gap,
      Wrap(
        children: [
          if (!family.guest)
            TextButton.icon(
              onPressed: () async {
                final value = await input(
                  'Voor de volgende ouder',
                  'Notitie',
                  log.note,
                );
                if (value != null) change(() => log.note = value);
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Notitie'),
            ),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: handover()));
              warning('Overdracht gekopieerd.');
            },
            icon: const Icon(Icons.copy),
            label: const Text('Kopiëren'),
          ),
        ],
      ),
    ]),
    gap,
    ListTile(
      leading: const Icon(Icons.group_outlined),
      title: const Text('Samen zorgen'),
      subtitle: Text(
        family.guest
            ? 'Oppasmodus'
            : family.linked
            ? 'Gezin beheren'
            : direct
            ? (paired ? status : 'Supabase • Gezin starten of QR-code scannen')
            : 'Ouders en oppas koppelen',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: sharing,
    ),
    if (!family.guest)
      ListTile(
        leading: const Icon(Icons.picture_as_pdf_outlined),
        title: const Text('Consultatiebureau'),
        subtitle: const Text('Pdf over 7, 14 of 30 dagen'),
        onTap: report,
      ),
    SwitchListTile(
      title: const Text('Flesmeldingen'),
      subtitle: Text(
        kIsWeb
            ? 'Houd de pagina open. Een browser kan meldingen vertragen.'
            : 'Op dit toestel. Meldingen kunnen vertraagd zijn. Controleer zelf de tijd.',
      ),
      value: alertsOn,
      onChanged: (_) => toggleAlerts(),
    ),
    SwitchListTile(
      title: const Text('Nachtmodus'),
      value: night.value,
      onChanged: (_) => toggleNight(),
    ),
  ];
}
