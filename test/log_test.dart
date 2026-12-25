import 'package:flutter_test/flutter_test.dart';
import 'package:kleintje/log.dart';

void main() {
  final start = DateTime(2026, 1, 1, 23, 45);
  DateTime plus(int minutes) => start.add(Duration(minutes: minutes));
  test('De vroegste grens geldt, ook op de seconde van verlopen', () {
    final log = Log()..made = start;
    expect(log.deadline, plus(60));
    log.sip = plus(5);
    expect(log.deadline, plus(35));
    expect(log.expired(plus(35).subtract(const Duration(seconds: 1))), isFalse);
    expect(log.expired(plus(35)), isTrue);
    log.sip = plus(45);
    expect(log.deadline, plus(60));
  });
  test('Herstart bewaart de timers en het minimum', () {
    final log = Log()
      ..made = start
      ..sip = plus(2)
      ..asleep = plus(3)
      ..goal = 600;
    final loaded = Log.read(log.save());
    expect(loaded.deadline, plus(32));
    expect(loaded.slept(start, plus(20)).inMinutes, 12);
    expect(loaded.goal, 600);
  });
  test('Alleen gedronken melk op dag van eerste slok', () {
    final log = Log()
      ..made = start
      ..sip = plus(4);
    expect(log.total(start), 0);
    log.finish(80, plus(16));
    expect(log.made, isNull);
    expect(log.sip, isNull);
    log.made = plus(17);
    log.finish(0, plus(18));
    final copy = Log.read(log.save());
    expect(copy.total(start), 80);
    expect(copy.total(plus(20)), 0);
    expect(copy.entries.last.kind, Kind.discarded);
  });
  test('Slaap wordt verdeeld over twee kalenderdagen', () {
    final log = Log();
    log.entries.add(Entry(Kind.sleep, start, end: plus(80)));
    expect(log.slept(start, plus(90)).inMinutes, 15);
    expect(log.slept(plus(30), plus(90)).inMinutes, 65);
    expect(log.slept(shift(start, -1), plus(90)), Duration.zero);
  });
}
