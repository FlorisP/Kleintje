part of 'main.dart';

class ScanInvite extends StatefulWidget {
  const ScanInvite({super.key});
  @override
  State<ScanInvite> createState() => _ScanState();
}

class _ScanState extends State<ScanInvite> {
  bool finished = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Uitnodiging scannen')),
    body: SafeArea(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(18),
            child: Text('Richt je camera op de QR-code van de andere ouder.'),
          ),
          Expanded(
            child: MobileScanner(
              errorBuilder: (context, error, child) => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Camera niet beschikbaar. Geef Kleintje cameratoegang of plak de uitnodiging.',
                  ),
                ),
              ),
              onDetect: (capture) {
                if (finished || !mounted) return;
                for (final item in capture.barcodes) {
                  final raw = item.rawValue;
                  if (raw != null && item.format == BarcodeFormat.qrCode) {
                    finished = true;
                    Navigator.pop(context, raw);
                    return;
                  }
                }
              },
            ),
          ),
          TextButton(
            onPressed: () {
              finished = true;
              Navigator.pop(context, 'paste');
            },
            child: const Text('Uitnodiging plakken'),
          ),
        ],
      ),
    ),
  );
}

extension Onboarding on _HomeState {
  Future<void> startCloud() async {
    final choice = await sheet<String>('Samen zorgen', [
      const Center(
        child: CustomPaint(size: Size(104, 90), painter: Fox()),
      ),
      gap,
      const Text(
        'Deel één dagboek via Supabase. Kleintje meldt elk toestel anoniem aan. Je hebt geen e-mailadres of wachtwoord nodig.',
      ),
      gap,
      FilledButton.icon(
        onPressed: () => Navigator.pop(context, 'scan'),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('QR-code scannen'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, 'paste'),
        child: const Text('Uitnodiging plakken'),
      ),
      const Divider(),
      option(
        'Gezin starten',
        'Alleen op de eerste telefoon. Gebruik je eigen Supabase-project.',
        'create',
      ),
      option(
        'Andere verbinding',
        'Bestaande wifi- of Tailscale-koppeling',
        'other',
      ),
    ]);
    if (choice == null || !mounted) return;
    if (choice == 'other') {
      await pairMenu();
      return;
    }
    Project project;
    String? code;
    try {
      if (choice == 'create') {
        var url = const String.fromEnvironment('KLEINTJE_PROJECT_URL');
        var key = const String.fromEnvironment('KLEINTJE_PROJECT_KEY');
        final done = await sheet<bool>('Supabase instellen', [
          Text(
            url.isEmpty || key.isEmpty
                ? 'Zet Anonymous Sign-Ins aan en voer kleintje.sql uit. Kopieer de gegevens uit Connect in je eigen project.'
                : 'Je project is ingevuld. Kies Verder zodra anoniem aanmelden aanstaat en je kleintje.sql hebt uitgevoerd.',
          ),
          gap,
          TextFormField(
            initialValue: url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Project URL',
              hintText: 'https://….supabase.co',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => url = v,
          ),
          gap,
          TextFormField(
            initialValue: key,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Publishable key',
              hintText: 'sb_publishable_…',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => key = v,
          ),
          gap,
          const Text('Gebruik nooit een secret key of databasewachtwoord.'),
          gap,
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Verder'),
          ),
        ]);
        if (done != true || !mounted) return;
        project = Project(url, key);
      } else {
        var raw = choice == 'scan'
            ? await Navigator.push<String>(
                context,
                MaterialPageRoute(builder: (_) => const ScanInvite()),
              )
            : 'paste';
        if (!mounted) return;
        if (raw == 'paste')
          raw = await input('Uitnodiging plakken', 'Volledige uitnodiging', '');
        if (raw == null || !mounted) return;
        (project, code) = Project.parse(raw);
      }
    } catch (e) {
      if (mounted) warning(e.toString());
      return;
    }
    final message = code == null
        ? 'Je lokale dagboek wordt gekopieerd naar dit project. Bewaar dit toestel. Verwijdering van de app kan je beheerderstoegang wissen.'
        : 'Vertrouw je de afzender? Je opent het gedeelde dagboek. Je eigen lokale registraties blijven apart op dit toestel.';
    if (!await confirm(
      code == null ? 'Gezin starten?' : 'Gezin koppelen?',
      '${project.url}\n\n$message\n\nVoor gedeelde invoer is internet nodig.',
      code == null ? 'Gezin starten' : 'Koppelen',
    ))
      return;
    if (!mounted || busy) return;
    updateView(() => connectingCloud = true);
    final cloud = Cloud(project);
    await remote(() async {
      await cloud.login(first: true);
      await cloud.call(
        code == null ? 'create' : 'join',
        code == null ? {'log': jsonDecode(log.save())} : {'code': code},
      );
      await store.setString('family', 'cloud');
      if (!mounted) return;
      updateView(() {
        family = Family()
          ..cloud = cloud
          ..key = 'cloud';
        offline = true;
        log = Log();
        history = null;
        tab = 0;
      });
    });
    if (family.cloud != null) {
      await refresh();
    } else {
      cloud.client.close();
    }
    if (mounted) updateView(() => connectingCloud = false);
  }

  Future<void> inviteQr(String code) async {
    final text = family.cloud!.project.invitation(code);
    await sheet<void>('Eenmalige uitnodiging', [
      const Text(
        'Op de andere telefoon kies je Zorg → Samen zorgen → QR-code scannen. De uitnodiging is 15 minuten geldig.',
      ),
      gap,
      Center(
        child: QrImageView(
          data: text,
          backgroundColor: Colors.white,
          size: 265,
          padding: const EdgeInsets.all(18),
        ),
      ),
      gap,
      const Text('Deel deze code alleen met de bedoelde verzorger.'),
      gap,
      FilledButton.icon(
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: text));
          if (mounted) {
            Navigator.pop(context);
            warning('Uitnodiging gekopieerd.');
          }
        },
        icon: const Icon(Icons.copy),
        label: const Text('Uitnodiging kopiëren'),
      ),
    ]);
  }
}
