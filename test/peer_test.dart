import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:kleintje/log.dart';
import 'package:kleintje/peer.dart';
import 'package:kleintje/merge.dart';

void main() {
  test(
    'Twee telefoons delen een versleutelde registratie in beide richtingen',
    () async {
      final a = Peer(port: 0);
      final key = Peer.generate();
      final done = Completer<Map>();
      Map? received;
      await a.start(key, '', () => {'log': 'luier'}, (m) => received = m);
      final b = Peer(port: a.listener!.port);
      addTearDown(a.stop);
      addTearDown(b.stop);
      await b.start(key, '127.0.0.1', () => {'log': 'slapen'}, done.complete);
      expect(await done.future.timeout(const Duration(seconds: 4)), {
        'log': 'luier',
      });
      expect(received, {'log': 'slapen'});
    },
  );
  test(
    'Offline gebeurtenissen blijven behouden en verwijderingen blijven weg',
    () {
      final a = Replica(), b = Replica();
      final now = DateTime.now();
      var first = Log()..entries.add(Entry(Kind.milk, now, ml: 40));
      var second = Log()..entries.add(Entry(Kind.wet, now));
      Map pack(Log l, Replica r) =>
          jsonDecode(jsonEncode({'log': jsonDecode(l.save()), 'replica': r}));
      final before = first.save();
      first.asleep = now;
      a.track(before, first.save(), 10);
      first = Log.read(a.combine(first, pack(second, b)));
      second = Log.read(b.combine(second, pack(first, a)));
      expect(second.entries.length, 2);
      expect(second.asleep, now);
      expect(second.total(now), 40);
      final prev = second.save();
      second.entries.removeWhere((e) => e.kind == Kind.milk);
      second.asleep = null;
      b.track(prev, second.save(), 20);
      first = Log.read(a.combine(first, pack(second, b)));
      expect(first.asleep, isNull);
      expect(first.entries.length, 1);
      expect(first.total(now), 0);
    },
  );
}
