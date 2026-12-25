import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kleintje/log.dart';
import 'package:kleintje/main.dart';
import 'home_test.dart' show Memory;

void main() {
  test('Commando’s hebben een expliciete eenheid of activiteit', () {
    expect(command('Flesje 80 milliliter.'), '80 ml');
    expect(command('Poep luier'), 'Poepluier');
    expect(command('0 ml'), isNull);
    expect(command('geen 60 ml'), isNull);
    expect(command('Ze slaapt'), 'Slapen');
  });
  test('Voorraad en notitie overleven een herstart', () {
    final data = Log()
      ..note = 'Even rust'
      ..stock = [
        Portion(DateTime.now(), 90, true),
        Portion(DateTime.now(), 70, false),
      ];
    final copy = Log.read(data.save());
    expect(copy.note, data.note);
    expect(copy.supply(true), 90);
    expect(copy.supply(false), 70);
    expect(copy.total(DateTime.now()), 0);
  });
  testWidgets('Nachtmodus, steminvoer, overdracht en voorraad', (t) async {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = Memory();
    await t.pumpWidget(Kleintje(storage: store));
    await t.pumpAndSettle();
    Future<void> tap(Finder item) async {
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await tap(find.byTooltip('Nachtmodus'));
    expect(store.values['night'], 'true');
    await tap(find.byTooltip('Spraakbediening'));
    await t.enterText(find.widgetWithText(TextField, 'Opdracht'), '85 ml');
    await t.pumpAndSettle();
    await tap(find.text('Bevestig • 85 ml'));
    await tap(find.text('Zorg'));
    expect(find.textContaining('Laatste voeding 85 ml'), findsOneWidget);
    await tap(find.text('Notitie'));
    await t.enterText(
      find.byType(TextFormField),
      'Favoriete knuffel ligt klaar',
    );
    await tap(find.text('Opslaan'));
    expect(find.textContaining('Favoriete knuffel'), findsOneWidget);
    await tap(find.text('Voorraad'));
    expect(find.text('Koelkast'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
