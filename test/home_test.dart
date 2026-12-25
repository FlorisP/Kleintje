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
    await tap('Flesje');
    await tap('Nu gemaakt');
    await tap('Eerste slok nu');
    await tap('Gedronken ml invullen');
    await input('70');
    expect(find.text('Nog 460 ml tot minimum'), findsOneWidget);
    await tap('Luier');
    await tap('Plas en poep');
    await tap('Slapen');
    await tap('Wakker');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(Kleintje(storage: store));
    await tester.pumpAndSettle();
    expect(find.text('Nog 460 ml tot minimum'), findsOneWidget);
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
      final item = text == 'Flesje'
          ? find.text(text).first
          : find.text(text).last;
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(Kleintje(storage: store));
    await t.pumpAndSettle();
    expect(find.text('Nu opslaan').hitTestable(), findsOneWidget);
    await t.enterText(find.byType(TextField), '85');
    await tap('Nu opslaan');
    expect(saved().entries.single.ml, 85);
    await t.tap(find.widgetWithText(ActionChip, '85 ml'));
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
    await tap('Flesje');
    await tap('Nu gemaakt');
    final made = saved().made;
    expect(made, isNotNull);
    await tap('Achteraf invullen');
    await tap('Poepluier');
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
    await t.enterText(find.byType(TextField), '115');
    await tap(find.text('Opslaan'));
    expect(saved().total(DateTime.now()), 0);
    expect(saved().total(shift(DateTime.now(), -1)), 115);
    await t.pumpWidget(const SizedBox());
  });
}
