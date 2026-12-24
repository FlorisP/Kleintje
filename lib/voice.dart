part of 'main.dart';

String? command(String spoken) {
  final s = spoken.trim().toLowerCase().replaceAll(RegExp(r'[.!?]$'), '');
  final volume = RegExp(
    r'^(?:flesje |fles |voeding )?([1-9]\d{0,3})\s*(?:ml|milliliter)(?: gedronken)?$',
  ).firstMatch(s);
  if (volume != null) return '${volume[1]} ml';
  return switch (s) {
    'plasluier' || 'plas luier' => 'Plasluier',
    'poepluier' || 'poep luier' => 'Poepluier',
    'plas en poep' => 'Plas en poep',
    'slapen' || 'ze slaapt' => 'Slapen',
    'wakker' || 'ze is wakker' => 'Wakker',
    'eerste slok' => 'Eerste slok',
    'fles gemaakt' || 'flesje gemaakt' => 'Flesje gemaakt',
    _ => null,
  };
}

class Voice extends StatefulWidget {
  const Voice({super.key});
  @override
  State<Voice> createState() => _VoiceState();
}

class _VoiceState extends State<Voice> {
  final speech = SpeechToText();
  final text = TextEditingController();
  String status = 'Tik op Luisteren of gebruik het toetsenbord.';
  bool listening = false;
  Future<void> start() async {
    setState(() {
      listening = true;
      status = 'Microfoon starten…';
    });
    try {
      final ok = await speech.initialize(
        onError: (_) {
          if (mounted)
            setState(() {
              listening = false;
              status = 'Geen herkenning. Probeer opnieuw of typ.';
            });
        },
        onStatus: (s) {
          if (mounted && s == 'done')
            setState(() {
              listening = false;
              status = 'Controleer de tekst.';
            });
        },
      );
      if (!mounted) return;
      if (!ok) throw StateError('permission');
      setState(() => status = 'Ik luister…');
      await speech.listen(
        localeId: 'nl_NL',
        onResult: (r) {
          if (mounted)
            setState(() {
              text.text = r.recognizedWords;
              if (r.finalResult) {
                listening = false;
                status = 'Controleer de tekst.';
              }
            });
        },
      );
    } catch (_) {
      if (mounted)
        setState(() {
          status = 'Geen microfoon of toestemming. Typ je opdracht.';
          listening = false;
        });
    }
  }

  @override
  void dispose() {
    if (speech.isListening) speech.cancel();
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = command(text.text);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title('Spraakbediening', 24),
          gap,
          const Text(
            'Zeg “80 ml”, “plasluier”, “poepluier”, “plas en poep”, “slapen”, “wakker”, “flesje gemaakt” of “eerste slok”. Je apparaat kan audio naar een spraakdienst sturen.',
          ),
          gap,
          Text(status),
          gap,
          OutlinedButton.icon(
            onPressed: listening
                ? () async {
                    await speech.stop();
                    if (mounted) setState(() => listening = false);
                  }
                : start,
            icon: const Icon(Icons.mic),
            label: Text(listening ? 'Stop' : 'Luisteren'),
          ),
          gap,
          TextField(
            controller: text,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Opdracht',
              border: OutlineInputBorder(),
            ),
          ),
          gap,
          FilledButton(
            onPressed: result == null || listening
                ? null
                : () => Navigator.pop(context, result),
            child: Text(
              result == null ? 'Wacht op opdracht' : 'Bevestig • $result',
            ),
          ),
        ],
      ),
    );
  }
}

extension Commands on _HomeState {
  Future<void> voice() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const SafeArea(child: Voice()),
    );
    if (!mounted || result == null) return;
    if (result.endsWith(' ml')) {
      final ml = int.parse(result.split(' ').first);
      if (log.made != null) {
        if (log.sip == null) {
          warning('Registreer eerst de eerste slok van de open fles.');
          return;
        }
        if (await confirm(
          'Open fles afsluiten?',
          '$ml ml gedronken. Gooi het restje weg.',
          'Fles afsluiten',
        ))
          change(() => log.finish(ml, now));
      } else {
        change(() => log.entries.add(Entry(Kind.milk, now, ml: ml)));
      }
    } else if (result == 'Slapen' || result == 'Wakker') {
      if ((result == 'Slapen') == (log.asleep == null)) {
        sleep();
      } else {
        warning('De slaaptimer staat al goed.');
      }
    } else if (result == 'Flesje gemaakt') {
      if (log.made == null) {
        await bottle();
      } else {
        warning('Er is al een open fles.');
      }
    } else if (result == 'Eerste slok') {
      if (log.made != null && log.sip == null && !log.expired(DateTime.now())) {
        change(() => log.sip = now);
      } else {
        warning('Geen geschikte open fles.');
      }
    } else {
      change(
        () => log.entries.add(Entry(Kind.values[names.indexOf(result)], now)),
      );
    }
  }
}
