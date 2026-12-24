part of 'main.dart';

extension Pairing on _HomeState {
  bool get direct =>
      !kIsWeb &&
      family.cloud == null &&
      family.server.isEmpty &&
      const String.fromEnvironment('REINTJE_SERVER').isEmpty;
  bool get paired => pairKey.isNotEmpty;
  bool get fresh =>
      lastSync != null && DateTime.now().difference(lastSync!).inSeconds < 20;
  String get status {
    if (lastSync == null) return 'Wacht op de andere telefoon';
    final t = lastSync!;
    return '${fresh ? "Laatst gedeeld" : "Geen recente sync"} • ${t.day}/${t.month} om ${clock(t)}:${two(t.second)}';
  }

  Map snapshot() => {
    'log': jsonDecode(log.save()),
    'replica': replica.toJson(),
  };
  void incoming(Map incoming) {
    if (!mounted || !paired) throw StateError('Geen koppeling');
    if (!showingCode && ModalRoute.of(context)?.isCurrent != true)
      throw StateError('Bezig met invoeren');
    final before = jsonEncode(snapshot());
    final merged = replica.combine(log, incoming);
    updateView(() {
      lastSync = DateTime.now();
      now = lastSync!;
      if (merged != log.save()) log = Log.read(merged);
    });
    if (before != jsonEncode(snapshot())) {
      planAlert();
      persist();
    }
  }

  Future<void> startPair(String key, String host) async {
    try {
      await peer.start(key, host, snapshot, incoming);
      await store.setString('pairing', jsonEncode({'key': key, 'host': host}));
      if (!mounted) return;
      updateView(() {
        pairKey = key;
        pairHost = host;
        lastSync = null;
      });
    } catch (_) {
      peer.stop();
      if (mounted)
        warning(
          'Koppelen lukt niet. Controleer je netwerk en open de app opnieuw.',
        );
    }
  }

  Future<void> showCode() async {
    List<String> addresses = [];
    try {
      addresses = await Peer.addresses();
    } catch (_) {}
    if (!mounted) return;
    String? address = await sheet<String>('Kies een verbinding', [
      title('Tailscale', 18),
      const Text(
        'Zet Tailscale op beide telefoons aan. Vergelijk het IPv4-adres hieronder met dat van telefoon 1 in de Tailscale-app.',
      ),
      for (final ip in addresses.where(tailAddress))
        option(ip, 'Controleer dit adres in Tailscale', ip),
      option(
        'Tailscale-adres invoeren',
        'Kopieer het 100.x.x.x-adres van telefoon 1.',
        'manual',
      ),
      if (addresses.any((ip) => !tailAddress(ip))) ...[
        gap,
        title('Alleen lokaal', 18),
        for (final ip in addresses.where((ip) => !tailAddress(ip)))
          option(ip, 'Zelfde wifi-netwerk', ip),
      ],
    ]);
    if (address == 'manual') {
      address = await input('Tailscale op telefoon 1', 'IPv4-adres', '');
      if (address != null && !tailAddress(address)) {
        warning(
          'Gebruik het IPv4-adres uit Tailscale, van 100.64.0.0 tot 100.127.255.255.',
        );
        return;
      }
    }
    if (address == null || !mounted) return;
    if (!paired) await startPair(Peer.generate(), '');
    if (!paired || !mounted) return;
    final code = 'Reintje1|$address|$pairKey';
    showingCode = true;
    try {
      await sheet<void>('Koppel telefoon 2', [
        Text('${tailAddress(address) ? "Tailscale" : "Lokaal"} • $address'),
        gap,
        const Text(
          'Scan met de camera van telefoon 2 en kopieer de tekst. Of stuur de code privé. Kies op telefoon 2 bij Zorg voor Samen zorgen en Code invoeren.',
        ),
        gap,
        Center(
          child: QrImageView(
            data: code,
            size: 212,
            backgroundColor: Colors.white,
          ),
        ),
        gap,
        const Text(
          'De code geeft volledige toegang zolang de koppeling bestaat. Deel hem alleen met de andere ouder.',
        ),
        gap,
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (mounted) warning('Koppelcode gekopieerd.');
          },
          icon: const Icon(Icons.copy),
          label: const Text('Koppelcode kopiëren'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Klaar'),
        ),
      ]);
    } finally {
      showingCode = false;
    }
  }

  Future<void> joinPeer() async {
    final raw = await input('Koppelen', 'Plak de volledige code', '');
    if (raw == null || !mounted) return;
    final parts = raw.trim().split('|');
    if (parts.length != 3 ||
        parts.first != 'Reintje1' ||
        !RegExp(r'^[A-Za-z0-9_-]{43}=$').hasMatch(parts.last) ||
        parts[1].isEmpty) {
      warning('Ongeldige code. Kopieer de hele tekst inclusief Reintje1.');
      return;
    }
    if (paired && parts.last != pairKey) {
      warning('Verbreek eerst de bestaande koppeling.');
      return;
    }
    if (!paired &&
        !await confirm(
          'Samenvoegen?',
          'Jullie delen je volledige lokale dagboeken, inclusief notities en voorraad. Beide telefoons houden een kopie. Gebruik alleen een code van de andere ouder.',
          'Koppelen',
        ))
      return;
    await startPair(parts.last, parts[1]);
  }

  Future<void> configureServer() async {
    final value = await input(
      'Eigen Tailscale-server',
      'https://naam.netwerk.ts.net',
      '',
    );
    if (value == null || !mounted) return;
    final endpoint = tailServer(value);
    if (endpoint == null) {
      warning(
        'Gebruik het volledige HTTPS-adres van Tailscale Serve, zonder pad.',
      );
      return;
    }
    if (!await confirm(
      'Server controleren?',
      'Gebruik alleen jullie eigen server. Na Gezin starten zal de beheerder van $endpoint het dagboek kunnen lezen.',
      'Controleer verbinding',
    ))
      return;
    await remote(() async {
      final candidate = Family()..server = endpoint;
      final result = await candidate.call('status');
      if (result['service'] != 'reintje') throw 'Geen Kleintje-server gevonden.';
      await store.setString('tailServer', endpoint);
      if (mounted) updateView(() => family = candidate);
    });
    if (mounted && !direct) await sharing();
  }

  Future<void> pairMenu() async {
    final action = await sheet<String>('Samen zorgen', [
      if (paired) ...[
        title(status, 17),
        gap,
        if (pairHost.isNotEmpty)
          Text(
            '${tailAddress(pairHost) ? "Tailscale-adres" : "Lokaal adres"} • $pairHost',
          ),
        if (!fresh)
          const Text(
            'Open op beide telefoons het scherm Vandaag. Controleer of Tailscale op beide toestellen verbonden is en of telefoon 1 inkomende verbindingen toestaat.',
          ),
        gap,
      ],
      const Text(
        'Met Tailscale werkt de koppeling ook via mobiel internet. Gebruik op beide telefoons hetzelfde Tailscale-netwerk. Houd beide apps open om te synchroniseren.',
      ),
      gap,
      if (!paired || pairHost.isEmpty)
        option(
          paired ? 'Koppelcode tonen' : 'Telefoon 1 • Code maken',
          'Deze telefoon ontvangt de verbinding.',
          'show',
        ),
      if (!paired || pairHost.isNotEmpty)
        option(
          paired ? 'Adres bijwerken' : 'Telefoon 2 • Code invoeren',
          'Kopieer de code van telefoon 1.',
          'join',
        ),
      if (!paired)
        option(
          'Eigen Tailscale-server',
          'Voor een computer die altijd aanstaat.',
          'server',
        ),
      if (paired) ...[
        const Text(
          'Bij een ander wifi-adres maak je op telefoon 1 de code opnieuw zichtbaar en werk je op telefoon 2 het adres bij. Wijzig dezelfde timer of portie niet tegelijk.',
        ),
        option(
          'Koppeling verbreken',
          'Beide telefoons behouden hun eigen kopie.',
          'stop',
        ),
      ],
    ]);
    if (!mounted) return;
    if (action == 'server') await configureServer();
    if (action == 'show') await showCode();
    if (action == 'join') await joinPeer();
    if (action == 'stop' &&
        await confirm(
          'Koppeling verbreken?',
          'Gegevens blijven op beide telefoons staan. De telefoon die de code maakte kan deze ongeldig maken door zelf te ontkoppelen.',
          'Ontkoppelen',
        )) {
      peer.stop();
      await store.remove('pairing');
      if (mounted)
        updateView(() {
          pairKey = '';
          pairHost = '';
          lastSync = null;
        });
    }
  }
}
