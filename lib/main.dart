import 'dart:async';
import 'dart:math' show min;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'log.dart';
import 'fox.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'alerts.dart';
import 'family.dart';
import 'cloud.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'tailnet.dart';
import 'merge.dart';
import 'peer_stub.dart' if (dart.library.io) 'peer.dart';
import 'package:qr_flutter/qr_flutter.dart';
part 'pairing.dart';
part 'tools.dart';
part 'onboarding.dart';
part 'voice.dart';

final night = ValueNotifier(false);

const ink = Color(0xff263f39),
    green = Color(0xff216656),
    bg = Color(0xfffffaf3),
    peach = Color(0xffffe2bf),
    mint = Color(0xffdff1e8),
    lilac = Color(0xffebe6fb);
const names = [
  'Flesje',
  'Slapen',
  'Poepluier',
  'Plasluier',
  'Plas en poep',
  'Fles weggegooid',
];
const icons = [
  Icons.water_drop_rounded,
  Icons.bedtime_rounded,
  Icons.child_care,
  Icons.child_care,
  Icons.child_care,
  Icons.delete_outline,
];
String two(int n) => n.toString().padLeft(2, '0');
String clock(DateTime t) => '${two(t.hour)}:${two(t.minute)}';
String length(Duration d) => d.inHours == 0
    ? '${d.inMinutes} min'
    : '${d.inHours} u ${two(d.inMinutes % 60)}';
String date(DateTime t) =>
    "${t.day} ${'januari februari maart april mei juni juli augustus september oktober november december'.split(' ')[t.month - 1]} ${t.year}";
Text title(String text, [double size = 20]) => Text(
  text,
  style: TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: -.5,
  ),
);
const gap = SizedBox(height: 14);
void main() => runApp(const Reintje());

class Reintje extends StatelessWidget {
  final SharedPreferencesAsync? storage;
  const Reintje({super.key, this.storage});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: night,
    builder: (_, dark, child) => MaterialApp(
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xff101b20),
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          brightness: Brightness.dark,
          primary: const Color(0xff9fdfc5),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
        ),
      ),
      title: 'Reintje',
      debugShowCheckedModeBanner: false,
      locale: const Locale('nl'),
      supportedLocales: const [Locale('nl')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          primary: green,
          onSurface: ink,
          surface: bg,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
      ),
      home: Home(storage: storage),
    ),
  );
}

class Home extends StatefulWidget {
  final SharedPreferencesAsync? storage;
  const Home({super.key, this.storage});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Log log = Log();
  final peer = Peer();
  String pairKey = '', pairHost = '';
  bool showingCode = false;
  bool connectingCloud = false;
  DateTime? lastSync;
  Replica replica = Replica();
  void updateView(VoidCallback callback) => setState(callback);
  int tab = 0;
  String? cloudError;
  Family family = Family();
  bool busy = false, offline = false, alertsOn = false, warned = false;
  final alerts = Alerts();
  DateTime? planned;
  Future<void> alertQueue = Future.value();
  Color tone(Color c) {
    if (!night.value) return c;
    if (c == peach) return const Color(0xff4b332a);
    if (c == mint) return const Color(0xff203f39);
    if (c == lilac) return const Color(0xff36324e);
    if (c == Colors.white) return const Color(0xff1a282e);
    return const Color(0xff602d32);
  }

  late final store = widget.storage ?? SharedPreferencesAsync();
  DateTime now = DateTime.now();
  DateTime? history;
  Timer? timer;
  bool ready = false, failed = false, error = false;
  Future<void> queue = Future.value();
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 1), (tick) {
      if (connectingCloud) return;
      if (!ready) return;
      if (family.guest && !busy && DateTime.now().isAfter(family.until!)) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        remote(local);
        return;
      }
      if (family.linked &&
          !busy &&
          tick.tick % 5 == 0 &&
          ModalRoute.of(context)?.isCurrent == true)
        refresh();
      checkAlert();
      final t = DateTime.now();
      if (paired && tick.tick % 5 == 0 ||
          log.made != null ||
          t.minute != now.minute ||
          day(t) != day(now))
        setState(() => now = t);
    });
  }

  Future<void> load() async {
    try {
      night.value = await store.getString('night') == 'true';
      alertsOn = await store.getString('alerts') == 'true';
      if (!kIsWeb) family.server = await store.getString('tailServer') ?? '';
      family.key = await store.getString('family') ?? '';
      if (family.key == 'cloud') {
        family.cloud = await Cloud.restore();
        if (family.cloud == null) throw StateError('Sessie ontbreekt');
      }
      if (family.linked) {
        offline = true;
        await refresh();
      } else {
        final source = await store.getString('reintje1');
        if (source != null) {
          log = Log.read(source);
          final meta = jsonDecode(source)['replica'];
          if (meta != null) replica = Replica.read(meta);
        }
        if (direct) {
          final raw = await store.getString('pairing');
          if (raw != null) {
            final params = jsonDecode(raw);
            await startPair(params['key'], params['host']);
          }
        }
        planAlert();
      }
      if (mounted) setState(() => ready = true);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void change(VoidCallback action) {
    if (family.linked) {
      if (busy || offline) {
        warning('Wacht op verbinding en probeer opnieuw.');
        return;
      }
      final before = log.save();
      now = DateTime.now();
      action();
      final data = log.save();
      log = Log.read(before);
      refresh(data: data);
      return;
    }
    final before = log.save();
    setState(() {
      now = DateTime.now();
      action();
    });
    if (direct) {
      if (paired) {
        replica.track(before, log.save(), now.microsecondsSinceEpoch);
      } else {
        replica = Replica();
      }
    }
    planAlert();
    persist();
    if (paired && pairHost.isNotEmpty) peer.sync();
  }

  void persist() {
    final data = direct
        ? jsonEncode({...jsonDecode(log.save()), 'replica': replica.toJson()})
        : log.save();
    queue = queue.then((_) async {
      try {
        await store.setString('reintje1', data);
        if (mounted && error) setState(() => error = false);
      } catch (_) {
        if (mounted) setState(() => error = true);
      }
    });
  }

  @override
  void dispose() {
    peer.stop();
    timer?.cancel();
    super.dispose();
  }

  Future<T?> sheet<T>(String heading, List<Widget> children) =>
      showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              22,
              0,
              22,
              22 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [title(heading, 24), gap, ...children],
            ),
          ),
        ),
      );
  Future<bool> confirm(String heading, String message, String action) async =>
      await sheet<bool>(heading, [
        Text(message),
        gap,
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuleren'),
        ),
      ]) ==
      true;
  Future<int?> amount(String heading, String message, {int? initial}) async {
    final key = GlobalKey<FormState>();
    var value = initial;
    void submit() {
      if (key.currentState!.validate()) Navigator.pop(context, value);
    }

    return sheet<int>(heading, [
      Text(message),
      gap,
      Form(
        key: key,
        child: TextFormField(
          initialValue: initial?.toString(),
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Hoeveelheid',
            suffixText: 'ml',
            border: OutlineInputBorder(),
          ),
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          validator: (s) {
            value = int.tryParse(s ?? '');
            return (value ?? 0) < 1 ? 'Vul een aantal groter dan 0 in' : null;
          },
          onFieldSubmitted: (_) => submit(),
        ),
      ),
      gap,
      FilledButton(onPressed: submit, child: const Text('Opslaan')),
    ]);
  }

  Future<void> goal() async {
    final value = await amount(
      'Dagminimum',
      'Gebruik de afspraak met je consultatiebureau of arts. Volg haar signalen en laat haar zelf stoppen met drinken.',
      initial: log.goal == 0 ? null : log.goal,
    );
    if (value != null) change(() => log.goal = value);
  }

  Future<void> bottle() async {
    if (await confirm(
      'Vers flesje gemaakt?',
      'Alleen voor net bereide kunstvoeding op kamertemperatuur. Geef direct. Reintje rekent voorzichtig met maximaal 1 uur vanaf bereiden en 30 minuten vanaf de eerste slok. De vroegste tijd telt. Volg altijd kortere instructies op de verpakking. Gooi restjes direct na het voeden weg. Zet meldingen aan via Zorg en controleer ook zelf de tijd.',
      'Nu gemaakt',
    ))
      change(() => log.made = now);
  }

  Future<void> finish() async {
    final value = await amount(
      'Hoeveel heeft ze gedronken?',
      'Vul alleen de gedronken melk in. Gooi het restje nu weg.',
    );
    if (value != null) change(() => log.finish(value, now));
  }

  Future<void> diaper([DateTime? at]) async {
    final choice = await sheet<Kind>('Luier verschoond', [
      for (final kind in [Kind.dirty, Kind.wet, Kind.both])
        ListTile(
          leading: const Icon(Icons.child_care),
          title: Text(names[kind.index]),
          trailing: const Icon(Icons.add),
          onTap: () => Navigator.pop(context, kind),
        ),
    ]);
    if (choice != null) change(() => log.entries.add(Entry(choice, at ?? now)));
  }

  void warning(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<DateTime?> pick(DateTime d, String label) async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      helpText: label,
    );
    if (time == null || !mounted) return null;
    final at = DateTime(d.year, d.month, d.day, time.hour, time.minute);
    if (at.isAfter(DateTime.now())) {
      warning('Kies een tijdstip in het verleden.');
      return null;
    }
    return at;
  }

  Future<void> past(DateTime d) async {
    final kind = await sheet<Kind>(date(d), [
      for (final k in [Kind.milk, Kind.sleep, Kind.dirty])
        ListTile(
          leading: Icon(icons[k.index]),
          title: Text(k == Kind.dirty ? 'Luier' : names[k.index]),
          onTap: () => Navigator.pop(context, k),
        ),
    ]);
    if (kind == null || !mounted) return;
    final at = await pick(
      d,
      kind == Kind.sleep ? 'Begin van dutje' : 'Tijdstip',
    );
    if (at == null || !mounted) return;
    if (kind == Kind.dirty) {
      await diaper(at);
      return;
    }
    if (kind == Kind.milk) {
      final value = await amount(
        'Voeding om ${clock(at)}',
        'Hoeveel heeft ze gedronken?',
      );
      if (value != null)
        change(() => log.entries.add(Entry(Kind.milk, at, ml: value)));
      return;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      helpText: 'Einde van dutje',
    );
    if (time == null || !mounted) return;
    var end = DateTime(d.year, d.month, d.day, time.hour, time.minute);
    if (end.isBefore(at)) {
      end = DateTime(d.year, d.month, d.day + 1, time.hour, time.minute);
      if (!await confirm(
        'Tot de volgende dag?',
        'Slaap van ${clock(at)} tot ${clock(end)} op ${date(end)}.',
        'Ja, volgende dag',
      ))
        return;
    }
    if (!mounted) return;
    if (end.isAfter(DateTime.now()) || !end.isAfter(at)) {
      warning('Kies een geldig einde in het verleden.');
      return;
    }
    if (log.overlaps(at, end)) {
      warning('Dit dutje overlapt met een andere slaapperiode.');
      return;
    }
    change(() => log.entries.add(Entry(Kind.sleep, at, end: end)));
  }

  Future<void> record() async {
    final value = await amount(
      'Losse voeding',
      'Hoeveel heeft ze gedronken? Je kiest hierna het tijdstip.',
    );
    if (value == null || !mounted) return;
    final t = DateTime.now();
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(t),
    );
    if (time == null || !mounted) return;
    var at = DateTime(t.year, t.month, t.day, time.hour, time.minute);
    if (at.isAfter(t)) {
      at = DateTime(t.year, t.month, t.day - 1, time.hour, time.minute);
      if (!await confirm(
        'Gisteren om ${clock(at)}?',
        'Dit tijdstip ligt vandaag nog in de toekomst.',
        'Gisteren opslaan',
      ))
        return;
    }
    change(() => log.entries.add(Entry(Kind.milk, at, ml: value)));
  }

  void sleep() => change(() {
    if (log.asleep == null) {
      log.asleep = now;
    } else {
      log.entries.add(Entry(Kind.sleep, log.asleep!, end: now));
      log.asleep = null;
    }
  });
  String last(Kind k) {
    final list =
        log.entries
            .where(
              (e) => k == Kind.dirty
                  ? [Kind.wet, Kind.both, Kind.dirty].contains(e.kind)
                  : e.kind == k,
            )
            .map((e) => k == Kind.sleep ? e.end! : e.at)
            .toList()
          ..sort();
    if (list.isEmpty) return 'Nog geen registratie';
    return '${length(now.difference(list.last))} geleden';
  }

  void help() {
    final items = [
      (
        'Luier controleren',
        last(Kind.dirty),
        'Voelt haar luier nat of vol? Verschoon haar als dat nodig is.',
      ),
      (
        'Honger?',
        last(Kind.milk),
        log.made != null
            ? 'Bij hongersignalen, controleer eerst de flestimer. Gooi een verlopen fles weg.'
            : 'Zoekt ze met haar mond of sabbelt ze op haar handjes? Bied voeding aan en let op verzadiging.',
      ),
      (
        'Moe?',
        log.asleep == null
            ? 'Laatste slaap · ${last(Kind.sleep)}'
            : 'Slaap loopt',
        'Gaapt ze of kijkt ze weg? Maak het rustig. Leg haar op haar rug in een leeg eigen bedje met een stevig, vlak matras.',
      ),
      (
        'Nabijheid of spelen',
        '',
        'Houd haar tegen je aan, probeer een boertje of praat zachtjes. Is ze alert? Speel even samen of fiets voorzichtig met haar beentjes.',
      ),
    ];
    sheet<void>('Ze jammert', [
      const Text(
        'Kijk eerst of ze normaal ademt en reageert. Bel 112 bij ernstige benauwdheid, blauwe lippen of als ze niet reageert.',
      ),
      gap,
      const Text(
        'Bel direct de huisarts of huisartsenpost bij sufheid, veel minder drinken, ontroostbaar huilen, koorts vanaf 38 °C onder 3 maanden of als je het niet vertrouwt.',
      ),
      for (final (label, info, body) in items) ...[
        gap,
        title(label, 18),
        if (info.isNotEmpty)
          Text(
            info,
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        Text(body),
      ],
      gap,
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Terug'),
      ),
    ]);
  }

  Widget panel(Color color, List<Widget> children) => Container(
    decoration: BoxDecoration(
      color: tone(color),
      borderRadius: BorderRadius.circular(24),
    ),
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  Widget active() {
    final left = log.deadline.difference(now);
    final expired = log.expired(now);
    return panel(expired ? const Color(0xffffd6ce) : mint, [
      title(
        expired
            ? 'Tijd om weg te gooien'
            : 'Nog ${two(left.inMinutes)}:${two(left.inSeconds % 60)}',
        23,
      ),
      Text(
        'Gemaakt om ${clock(log.made!)}${log.sip == null ? "" : " · Eerste slok ${clock(log.sip!)}"}',
      ),
      Text(
        'Uiterlijk weg om ${clock(log.deadline)}. Na de voeding meteen weggooien.',
      ),
      gap,
      if (log.sip == null && !expired)
        FilledButton(
          onPressed: () {
            if (!log.expired(DateTime.now())) change(() => log.sip = now);
          },
          child: const Text('Eerste slok nu'),
        ),
      if (log.sip != null)
        FilledButton(
          onPressed: finish,
          child: const Text('Gedronken ml invullen'),
        ),
      TextButton(
        onPressed: () async {
          if (await confirm(
            'Fles weggooien?',
            'Hiermee sluit je de fles af zonder gedronken melk te tellen.',
            'Weggooien',
          ))
            change(() => log.finish(0, now));
        },
        child: const Text('Weggooien zonder voeding'),
      ),
    ]);
  }

  Widget action(String label, IconData icon, Color color, VoidCallback tap) =>
      Expanded(
        child: Material(
          color: tone(color),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: tap,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 2),
              child: Column(
                children: [
                  Icon(icon, size: 28, color: night.value ? Colors.white : ink),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
  Widget hero(int milk) {
    final goalSet = log.goal > 0;
    return panel(peach, [
      Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Gedronken vandaag'),
                title('$milk ml', 34),
                if (goalSet)
                  Text(
                    milk >= log.goal
                        ? 'Minimum gehaald'
                        : 'Nog ${log.goal - milk} ml tot minimum',
                  ),
              ],
            ),
          ),
          const Flexible(
            flex: 2,
            child: AspectRatio(
              aspectRatio: 150 / 130,
              child: CustomPaint(painter: Fox()),
            ),
          ),
        ],
      ),
      if (goalSet) ...[
        gap,
        LinearProgressIndicator(
          value: min(1.0, milk / log.goal),
          minHeight: 9,
          borderRadius: BorderRadius.circular(12),
          backgroundColor: Colors.white70,
        ),
      ],
      if (!family.guest)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: goal,
            icon: Icon(goalSet ? Icons.edit_outlined : Icons.add, size: 18),
            label: Text(
              goalSet ? 'Dagminimum ${log.goal} ml' : 'Dagminimum instellen',
            ),
          ),
        ),
    ]);
  }

  Widget summary(DateTime d) {
    final events = log.on(d);
    final dirty = events
        .where((e) => [Kind.dirty, Kind.both].contains(e.kind))
        .length;
    final wet = events
        .where((e) => [Kind.wet, Kind.both].contains(e.kind))
        .length;
    return Row(
      children: [
        for (final (label, value) in [
          ('Slaap', length(log.slept(d, now))),
          ('Poep', '$dirty'),
          ('Plas', '$wet'),
        ])
          Expanded(child: Column(children: [title(value, 18), Text(label)])),
      ],
    );
  }

  Future<void> detail(Entry e) async {
    final lines = [
      date(e.at),
      if (e.made != null) 'Bereid op ${date(e.made!)} om ${clock(e.made!)}',
      if (e.kind != Kind.discarded)
        '${e.made != null ? "Eerste slok" : "Tijd"} ${clock(e.at)}',
      if (e.end != null) 'Einde ${clock(e.end!)}',
      if (e.ml > 0) '${e.ml} ml gedronken',
    ];
    if (await confirm(
      names[e.kind.index],
      lines.join('\n'),
      'Registratie verwijderen',
    ))
      change(() => log.entries.remove(e));
  }

  Widget timeline(DateTime d) {
    final entries = log.on(d);
    entries.addAll(
      log.entries.where(
        (e) =>
            e.kind == Kind.sleep &&
            e.at.isBefore(day(d)) &&
            e.end!.isAfter(day(d)),
      ),
    );
    return panel(Colors.white, [
      title('Dagboek'),
      if (entries.isEmpty) ...[
        gap,
        const Text('Nog geen afgeronde registraties.'),
      ],
      for (final e in entries)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: [
              mint,
              lilac,
              peach,
              peach,
              peach,
              bg,
            ][e.kind.index],
            child: Icon(icons[e.kind.index], color: ink, size: 20),
          ),
          title: Text(names[e.kind.index]),
          subtitle: e.kind == Kind.sleep
              ? Text(
                  '${length(e.end!.difference(e.at))} • tot ${clock(e.end!)}',
                )
              : e.ml > 0
              ? Text('${e.ml} ml')
              : null,
          trailing: Text(e.at.isBefore(day(d)) ? 'Gisteren' : clock(e.at)),
          onTap: family.guest ? null : () => detail(e),
        ),
    ]);
  }

  void settings() async {
    final choice = await sheet<String>('Instellingen', [
      ListTile(
        title: const Text('Dagminimum'),
        subtitle: Text(log.goal == 0 ? 'Geen minimum' : '${log.goal} ml'),
        onTap: () => Navigator.pop(context, 'goal'),
      ),
      if (log.goal > 0)
        ListTile(
          title: const Text('Minimum uitschakelen'),
          onTap: () => Navigator.pop(context, 'off'),
        ),
      gap,
      title('Over Reintje', 18),
      gap,
      const Text(
        'Dit dagboek geeft algemene suggesties. Bespreek de voeding met het consultatiebureau. Een dagminimum is geen reden om door te voeden als ze genoeg heeft.',
      ),
      gap,
      Text(
        family.cloud != null
            ? 'Jullie gedeelde dagboek staat in Supabase. De beheerder van het project kan dit lezen. Deze installatie bewaart je anonieme toegang. Wissen van appgegevens kan deze toegang verwijderen.'
            : direct
            ? 'De gegevens blijven op je telefoon en worden na koppeling met de andere ouder gedeeld. Ontkoppel voor je het dagboek wist. De andere kopie blijft bewaard.'
            : 'Je lokale dagboek blijft op dit apparaat. Bij gebruik van Samen zorgen staat je gedeelde dagboek op de gezinsserver. Wissen van appgegevens kan lokaal verlies en verlies van toegang veroorzaken.',
      ),
      gap,
      if (!family.linked && !paired)
        TextButton(
          onPressed: () => Navigator.pop(context, 'clear'),
          child: const Text('Alle gegevens wissen'),
        ),
    ]);
    if (choice == 'goal') await goal();
    if (choice == 'off') change(() => log.goal = 0);
    if (choice == 'clear' &&
        await confirm(
          'Alles wissen?',
          'Alle registraties, lopende timers en het dagminimum verdwijnen voorgoed.',
          'Definitief wissen',
        ))
      change(() => log = Log());
  }

  @override
  Widget build(BuildContext context) {
    if (connectingCloud)
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              gap,
              Text('Verbinden met Supabase…'),
            ],
          ),
        ),
      );
    if (!ready)
      return Scaffold(
        body: Center(
          child: failed
              ? const Text('Dagboek laden mislukt. Herstart de app.')
              : const CircularProgressIndicator(),
        ),
      );
    final today = day(now), d = history ?? today;
    final home = tab == 0;
    if (family.linked && offline && family.revision < 0)
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                cloudError ?? 'Geen verbinding met de gezinsserver.',
                textAlign: TextAlign.center,
              ),
              TextButton(
                onPressed: () => refresh(),
                child: const Text('Opnieuw verbinden'),
              ),
              TextButton(
                onPressed: () async {
                  if (await confirm(
                    'Lokale modus?',
                    'Je verliest de koppeling en mogelijk de enige beheerderstoegang.',
                    'Loskoppelen',
                  ))
                    await local();
                },
                child: const Text('Naar lokaal dagboek'),
              ),
            ],
          ),
        ),
      );
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        backgroundColor: tone(Colors.white),
        indicatorColor: tone(mint),
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() {
          tab = i;
          history = i == 1 ? today : null;
        }),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Vandaag',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_rounded),
            label: 'Dagboek',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_border),
            label: 'Zorg',
          ),
          if (!family.guest)
            NavigationDestination(
              icon: Icon(Icons.kitchen_outlined),
              label: 'Voorraad',
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: ListView(
              key: ValueKey(tab),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
              children: [
                Row(
                  children: [
                    Expanded(child: title('Reintje', 30)),
                    IconButton(
                      tooltip: 'Spraakbediening',
                      onPressed: voice,
                      icon: const Icon(Icons.mic_none_rounded),
                    ),
                    IconButton(
                      tooltip: 'Nachtmodus',
                      onPressed: toggleNight,
                      icon: Icon(
                        night.value
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                      ),
                    ),
                    if (!family.guest)
                      IconButton(
                        tooltip: 'Instellingen',
                        onPressed: settings,
                        icon: const Icon(Icons.tune_rounded),
                      ),
                  ],
                ),
                if (family.linked)
                  TextButton.icon(
                    onPressed: () => refresh(),
                    icon: Icon(
                      offline ? Icons.cloud_off : Icons.group_outlined,
                    ),
                    label: Text(
                      offline
                          ? 'Geen verbinding • Opnieuw proberen'
                          : family.guest
                          ? 'Oppas • Vernieuwen'
                          : family.cloud != null
                          ? 'Supabase • Vernieuwen'
                          : 'Gedeeld dagboek • Vernieuwen',
                    ),
                  ),
                if (paired)
                  TextButton.icon(
                    onPressed: pairMenu,
                    icon: Icon(
                      fresh ? Icons.sync : Icons.sync_problem_outlined,
                    ),
                    label: Text(status),
                  ),
                if (error)
                  TextButton(
                    onPressed: () => change(() {}),
                    child: const Text('Opslaan mislukt • Probeer opnieuw'),
                  ),
                if (tab == 2)
                  ...carePage()
                else if (tab == 3)
                  ...stockPage()
                else ...[
                  if (home) ...[
                    Text(date(today)),
                    gap,
                    if (log.made != null) ...[active(), gap],
                    hero(log.total(today)),
                    gap,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        action(
                          log.made == null ? 'Flesje' : 'Losse ml',
                          Icons.water_drop_rounded,
                          mint,
                          log.made == null ? bottle : record,
                        ),
                        const SizedBox(width: 10),
                        action(
                          log.asleep == null ? 'Slapen' : 'Wakker',
                          Icons.bedtime_rounded,
                          lilac,
                          sleep,
                        ),
                        const SizedBox(width: 10),
                        action(
                          'Luier',
                          Icons.child_care,
                          peach,
                          () => diaper(),
                        ),
                      ],
                    ),
                    if (log.asleep != null) ...[
                      gap,
                      Text(
                        'Slaapt sinds ${clock(log.asleep!)} · ${length(now.difference(log.asleep!))}',
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (log.made == null)
                      TextButton.icon(
                        onPressed: record,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Gedronken melk toevoegen'),
                      ),
                    gap,
                    FilledButton.icon(
                      onPressed: help,
                      icon: const Icon(Icons.favorite_outline),
                      label: const Text('Ze jammert • Wat kan ik doen?'),
                    ),
                    gap,
                    Text(
                      'Laatste voeding · ${last(Kind.milk)}',
                      textAlign: TextAlign.center,
                    ),
                  ] else ...[
                    if (log.made != null) ...[active(), gap],
                    if (!family.guest)
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Vorige dag',
                            onPressed: () =>
                                setState(() => history = shift(d, -1)),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Expanded(child: Center(child: title(date(d), 18))),
                          IconButton(
                            tooltip: 'Volgende dag',
                            onPressed: d.isBefore(today)
                                ? () => setState(() => history = shift(d, 1))
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    gap,
                    panel(peach, [title('${log.total(d)} ml gedronken')]),
                    gap,
                    if (!family.guest)
                      FilledButton.icon(
                        onPressed: () => past(d),
                        icon: const Icon(Icons.add),
                        label: const Text('Registratie toevoegen'),
                      ),
                  ],
                  const SizedBox(height: 22),
                  summary(d),
                  const SizedBox(height: 22),
                  timeline(d),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
