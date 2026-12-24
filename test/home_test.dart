import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reintje/main.dart';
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

    await tester.pumpWidget(Reintje(storage: store));
    await tester.pumpAndSettle();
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
    await tester.pumpWidget(Reintje(storage: store));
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
}
