import 'dart:convert';
import 'dart:math';

final _random = Random.secure();
String newId() =>
    base64Url.encode(List.generate(16, (_) => _random.nextInt(256)));

enum Kind { milk, sleep, dirty, wet, both, discarded, dry, food, medicine }

class Entry {
  final String? uid;
  final Kind kind;
  final DateTime at;
  final int ml;
  final DateTime? end, made;
  final int? pickedMl;
  final Map<String, String> info;
  String get description => [
    if (info.containsKey('wet'))
      "Plas ${info['wet']}/5 · Poep ${info['dirty']}/5",
    if (info.containsKey('item'))
      "${info['item']} · ${info['quantity']} ${info['unit']}",
    if (info.containsKey('by')) "Gegeven door ${info['by']}",
    if (info.containsKey('note')) info['note']!,
  ].join('\n');
  Entry(
    this.kind,
    this.at, {
    this.info = const {},
    this.ml = 0,
    this.end,
    this.made,
    this.pickedMl,
  }) : uid = newId();
  Entry.from(Map data)
    : uid = data['uid'],
      info = readInfo(data['info']),
      kind = Kind.values.byName(data['kind']),
      at = parse(data['at'])!,
      ml = data['ml'],
      pickedMl = data['pickedMl'],
      end = parse(data['end']),
      made = parse(data['made']);
  Map toJson() => {
    if (uid != null) 'uid': uid,
    'kind': kind.name,
    if (info.isNotEmpty) 'info': info,
    'at': stamp(at),
    'ml': ml,
    'end': stamp(end),
    'made': stamp(made),
    if (pickedMl != null) 'pickedMl': pickedMl,
  };
}

DateTime? parse(String? s) => s == null ? null : DateTime.parse(s).toLocal();
String? stamp(DateTime? t) => t?.toUtc().toIso8601String();
DateTime day(DateTime t) => DateTime(t.year, t.month, t.day);
DateTime shift(DateTime t, int n) => DateTime(t.year, t.month, t.day + n);

class Portion {
  final DateTime at;
  final int ml;
  final bool frozen;
  final String? uid;
  Portion(this.at, this.ml, this.frozen) : uid = newId();
  Portion.from(Map data)
    : at = parse(data['at'])!,
      ml = data['ml'],
      frozen = data['frozen'],
      uid = data['uid'];
  Map toJson() => {
    if (uid != null) 'uid': uid,
    'at': stamp(at),
    'ml': ml,
    'frozen': frozen,
  };
}

Map<String, String> readInfo(dynamic data) => data is Map
    ? {
        for (final e in data.entries)
          if (e.value is String) e.key as String: e.value as String,
      }
    : {};

Map<String, String> withNote(Map<String, String> info, String? previous) => {
  ...info,
  if (previous != null && previous.isNotEmpty)
    'note': [previous, if (info['note'] != null) info['note']!].join('\n'),
};

class Log {
  String? sleepType, sleepNote, bottleNote;
  void wake(DateTime at, [Map<String, String> info = const {}]) {
    entries.add(
      Entry(
        Kind.sleep,
        asleep!,
        end: at,
        info: withNote({
          if (sleepType != null) 'type': sleepType!,
          ...info,
        }, sleepNote),
      ),
    );
    asleep = null;
    sleepType = sleepNote = null;
  }

  List<Portion> stock = [];
  String note = '';
  int supply(bool frozen) =>
      stock.where((p) => p.frozen == frozen).fold(0, (n, p) => n + p.ml);

  int goal = 0;
  int? pickedMl;
  DateTime? made, sip, asleep;
  List<Entry> entries = [];
  Log();
  Log.read(String source) {
    final data = jsonDecode(source);
    goal = data['goal'];
    note = data['note'] ?? '';
    stock = [for (final p in data['stock'] ?? []) Portion.from(p)];
    made = parse(data['made']);
    pickedMl = made == null ? null : data['pickedMl'];
    sip = parse(data['sip']);
    asleep = parse(data['asleep']);
    sleepType = data['sleepType'];
    sleepNote = data['sleepNote'];
    bottleNote = data['bottleNote'];
    entries = [for (final item in data['entries']) Entry.from(item)];
  }
  String save() => jsonEncode({
    'goal': goal,
    'stock': stock,
    'note': note,
    'made': stamp(made),
    if (pickedMl != null) 'pickedMl': pickedMl,
    'sip': stamp(sip),
    'asleep': stamp(asleep),
    if (sleepType != null) 'sleepType': sleepType,
    if (sleepNote != null) 'sleepNote': sleepNote,
    if (bottleNote != null) 'bottleNote': bottleNote,
    'entries': entries,
  });
  DateTime get deadline {
    final limit = made!.add(const Duration(hours: 1));
    final drinking = sip?.add(const Duration(minutes: 30));
    return drinking != null && drinking.isBefore(limit) ? drinking : limit;
  }

  bool expired(DateTime now) => !now.isBefore(deadline);
  void finish(int amount, DateTime now, [Map<String, String> info = const {}]) {
    entries.add(
      Entry(
        amount == 0 ? Kind.discarded : Kind.milk,
        sip ?? now,
        ml: amount,
        info: withNote(info, bottleNote),
        made: made,
        pickedMl: pickedMl,
        end: now,
      ),
    );
    bottleNote = null;
    made = sip = null;
    pickedMl = null;
  }

  List<Entry> on(DateTime date) =>
      entries.where((e) => day(e.at) == day(date)).toList()
        ..sort((a, b) => b.at.compareTo(a.at));
  int total(DateTime date) => on(date).fold(0, (sum, e) => sum + e.ml);
  bool overlaps(DateTime start, DateTime end) =>
      (asleep != null && end.isAfter(asleep!)) ||
      entries.any(
        (e) =>
            e.kind == Kind.sleep && e.at.isBefore(end) && e.end!.isAfter(start),
      );
  Duration slept(DateTime date, DateTime now) {
    final start = day(date), stop = shift(date, 1);
    var sum = Duration.zero;
    for (final e in [
      ...entries,
      if (asleep != null) Entry(Kind.sleep, asleep!, end: now),
    ]) {
      if (e.kind != Kind.sleep) continue;
      final from = e.at.isBefore(start) ? start : e.at;
      final to = e.end!.isAfter(stop) ? stop : e.end!;
      if (to.isAfter(from)) sum += to.difference(from);
    }
    return sum;
  }
}
