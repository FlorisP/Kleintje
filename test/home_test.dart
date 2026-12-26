import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kleintje/main.dart';
import 'package:kleintje/log.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Memory extends Fake implements SharedPreferencesAsync {
  final values = <String, String>{};
  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  testWidgets('Hapje achteraf, medicijnen en luier met opmerking', (t) async {
    t.view.physicalSize = const Size(340, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = Memory();
    Log saved() => Log.read(store.values['reintje1']!);
    Future<void> tap(String label) async {
      final f = find.text(label).last;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    Future<void> fill(String key, String text) async {
      final f = find.byKey(ValueKey(key)).last;
      await t.ensureVisible(f);
      await t.enterText(f, text);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(Kleintje(storage: store));
    await t.pumpAndSettle();
    await tap('Hapjes');
    await tap('Fruit');
    await fill('Wat heeft ze gegeten?', 'Peer');
    await fill('Hoeveelheid', '3');
    await tap('lepels');
    await tap('Achteraf invullen');
    await tap('30 min terug');
    await tap('Opslaan');
    expect(saved().entries.single.info, {
      'type': 'Fruit',
      'item': 'Peer',
      'quantity': '3',
      'unit': 'lepels',
    });
    await tap('Medicijnen');
    await fill('Naam medicijn', 'Testmiddel');
    await fill('Gegeven dosis', '0,5');
    await tap('ml');
    await tap('Medicijn opslaan');
    expect(saved().entries.length, 1);
    await fill('Gegeven door', 'Reintje');
    await tap('Medicijn opslaan');
    expect(saved().entries.last.description, contains('0,5 ml'));
    expect(saved().entries.last.info['by'], 'Reintje');
    expect(saved().total(DateTime.now()), 0);
    await tap('Luier');
    await tap('Luier opslaan');
    expect(saved().entries.last.kind, Kind.dry);
    await tap('5');
    await tap('+ Opmerking');
    await fill('Opmerking', 'Zalf gesmeerd');
    await tap('Luier opslaan');
    expect(saved().entries.last.info, {
      'wet': '0',
      'dirty': '5',
      'note': 'Zalf gesmeerd',
    });
    expect(find.byType(TextField), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  test(
    'Opmerkingen blijven bewaard bij lopende timers en oude invoer blijft leesbaar',
    () {
      final start = DateTime(2026, 1, 1, 23);
      final log = Log()
        ..asleep = start
        ..sleepType = 'Nachtslaap'
        ..sleepNote = 'Rustig'
        ..made = start
        ..bottleNote = 'Fles klaar'
        ..entries.add(Entry(Kind.wet, start));
      final next = Log.read(log.save());
      next.finish(90, start);
      next.wake(start.add(const Duration(hours: 2)), {'note': 'Wakker'});
      final saved = Log.read(next.save());
      expect(saved.entries.first.info, isEmpty);
      expect(saved.entries[1].info['note'], 'Fles klaar');
      expect(saved.entries.last.info, {
        'type': 'Nachtslaap',
        'note': 'Rustig\nWakker',
      });
      expect(saved.sleepType, isNull);
      expect(saved.bottleNote, isNull);
    },
  );

  testWidgets('Fles, minimum, luier en slaap op een smal scherm', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = Memory();
    Future<void> tap(String text) async {
      final item = find.text(text).first;
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    Future<void> input(String value) async {
      await tester.enterText(find.byType(TextFormField), value);
      await tap('Opslaan');
    }

    await tester.pumpWidget(Kleintje(storage: store));
    await tester.pumpAndSettle();
    expect(find.text('Kleintje'), findsOneWidget);
    await tap('Dagminimum instellen');
    await input('530');
    await tap('120');
    await tap('Gepakt');
    expect(Log.read(store.values['reintje1']!).entries, isEmpty);
    await tap('Eerste slok nu');
    await tap('60');
    await tap('+10');
    await tap('Gegeven');
    expect(find.text('Nog 460 ml tot minimum'), findsOneWidget);
    await tap('Luier');
    await tap('3');
    await tester.tap(find.byKey(const ValueKey('Poep 2')));
    await tester.pumpAndSettle();
    await tap('Luier opslaan');
    await tap('Slapen');
    await tap('In slaap');
    await tap('Wakker');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(Kleintje(storage: store));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(find.text('Nog 460 ml tot minimum'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -390));
    await tester.pumpAndSettle();
    await tap('Ze jammert • Wat kan ik doen?');
    expect(find.text('Luier controleren'), findsOneWidget);
    await tap('Terug');
    await tester.tap(find.byIcon(Icons.menu_book_rounded));
    await tester.pumpAndSettle();
    expect(find.text('70 ml gedronken'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Direct melk, herhalen en achteraf zonder de fles te stoppen', (
    t,
  ) async {
    t.view.physicalSize = const Size(340, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = Memory();
    Log saved() => Log.read(store.values['reintje1']!);
    Future<void> tap(String text) async {
      final item = find.text(text).last;
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(Kleintje(storage: store));
    await t.pumpAndSettle();
    expect(find.text('Gegeven').hitTestable(), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.byIcon(Icons.schedule).first);
    await t.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    Navigator.of(t.element(find.byType(TimePickerDialog))).pop();
    await t.pumpAndSettle();
    await tap('90');
    await t.tap(find.byTooltip('5 ml minder'));
    await t.pumpAndSettle();
    await tap('Gegeven');
    expect(saved().entries.single.ml, 85);
    await tap('85');
    await t.pumpAndSettle();
    expect(saved().entries.length, 1);
    await tap('Achteraf invullen');
    await tap('30 min terug');
    await tap('Bereidingstijd toevoegen');
    await tap('Opslaan');
    expect(saved().entries.length, 2);
    final feed = saved().entries.last;
    expect(feed.ml, 85);
    expect(feed.made, feed.at);
    expect(
      DateTime.now().difference(feed.at).inMinutes,
      inInclusiveRange(30, 31),
    );
    await tap('120');
    await tap('Gepakt');
    final made = saved().made;
    expect(made, isNotNull);
    await tap('Achteraf invullen');
    await tap('Luier');
    await tap('4');
    await tap('15 min terug');
    await tap('Opslaan');
    expect(saved().entries.last.kind, Kind.dirty);
    expect(saved().made, made);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Slaap achteraf en melk op de vorige dag', (t) async {
    final store = Memory();
    Log saved() => Log.read(store.values['reintje1']!);
    Future<void> tap(Finder item) async {
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(Kleintje(storage: store));
    await t.pumpAndSettle();
    await tap(find.text('Achteraf invullen'));
    await tap(find.widgetWithText(ChoiceChip, 'Slapen'));
    await tap(find.text('Opslaan'));
    expect(find.textContaining('Wakker moet na'), findsOneWidget);
    await tap(find.text('60 min terug'));
    await tap(find.text('Opslaan'));
    final nap = saved().entries.single;
    expect(nap.end!.difference(nap.at).inMinutes, inInclusiveRange(59, 60));
    await tap(find.byIcon(Icons.menu_book_rounded));
    await tap(find.byTooltip('Vorige dag'));
    await tap(find.text('Registratie toevoegen'));
    await tap(find.widgetWithText(ChoiceChip, '120').last);
    await tap(find.byTooltip('5 ml minder').last);
    await tap(find.text('Opslaan'));
    expect(saved().total(DateTime.now()), 0);
    expect(saved().total(shift(DateTime.now(), -1)), 115);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Gepakt overleeft een herstart, alleen Gegeven telt', (t) async {
    final store = Memory();
    Log saved() => Log.read(store.values['reintje1']!);
    Future<void> tap(String label) async {
      final item = find.text(label).first;
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(Kleintje(storage: store));
    await t.pumpAndSettle();
    await tap('120');
    await tap('−30 min');
    await tap('Gepakt');
    final start = saved().made!;
    expect(saved().pickedMl, 120);
    expect(saved().entries, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(Kleintje(storage: store));
    await t.pumpAndSettle();
    expect(find.textContaining('Gepakt · 120 ml'), findsOneWidget);
    await tap('Luier');
    await tap('4');
    await tap('Luier opslaan');
    await tap('Melk');
    await tap('90');
    await t.tap(find.byTooltip('5 ml minder'));
    await t.pumpAndSettle();
    await tap('−15 min');
    await tap('Gegeven');
    final log = saved();
    expect(log.made, isNull);
    expect(log.pickedMl, isNull);
    final entry = log.entries.singleWhere((e) => e.kind == Kind.milk);
    expect(entry.made, start);
    expect(entry.at.difference(start).inMinutes, 15);
    expect(entry.pickedMl, 120);
    expect(log.total(entry.at), 85);
    expect(find.byType(TextField), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
