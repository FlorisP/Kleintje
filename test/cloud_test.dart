import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:kleintje/cloud.dart';
import 'package:kleintje/main.dart';
import 'home_test.dart' show Memory;

void main() {
  final project = Project(
    'https://projecttest123456789.supabase.co/',
    'sb_publishable_testtesttesttest',
  );
  const code = 'bf688a68-369e-4451-b06b-9ba350264a4a';
  test(
    'Uitnodiging bevat uitsluitend project, openbare sleutel en tijdelijke code',
    () {
      final text = project.invitation(code);
      final (p, c) = Project.parse(text);
      expect(p.url, project.url);
      expect(p.key, project.key);
      expect(c, code);
      expect(
        () => Project('https://x.supabase.co.example.com', project.key),
        throwsA(isA<String>()),
      );
      expect(
        () => Project(project.url, 'sb_secret_privatevalue'),
        throwsA(isA<String>()),
      );
      expect(() => Project.parse('niet geldig'), throwsA(isA<String>()));
    },
  );
  test(
    'Toestel gebruikt anonieme sessie en vernieuwt bij verlopen token',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      int calls = 0;
      final mock = MockClient((request) async {
        expect(request.headers['apikey'], project.key);
        final data = jsonDecode(request.body);
        calls++;
        if (calls == 1) {
          expect(request.url.path, '/auth/v1/signup');
          expect(data, {'data': {}});
          return Response(
            jsonEncode({
              'access_token': 'one',
              'refresh_token': 'two',
              'expires_in': 3600,
            }),
            200,
          );
        }
        if (calls == 2) return Response('{}', 401);
        if (calls == 3) {
          expect(request.url.path, '/auth/v1/token');
          expect(data['refresh_token'], 'two');
          return Response(
            jsonEncode({
              'access_token': 'new',
              'refresh_token': 'next',
              'expires_in': 3600,
            }),
            200,
          );
        }
        expect(request.headers['Authorization'], 'Bearer new');
        expect(request.url.path, '/rest/v1/rpc/kleintje_sync');
        expect(data['op'], 'join');
        expect(data['payload']['code'], code);
        return Response('{"key":"cloud"}', 200);
      });
      final cloud = Cloud(project, transport: mock);
      await cloud.login(first: true);
      expect((await cloud.call('join', {'code': code}))['key'], 'cloud');
      expect(calls, 4);
      expect((await Cloud.restore())!.project.url, project.url);
      await Cloud.clear();
      expect(await Cloud.restore(), isNull);
    },
  );
  test('Een bestaand project blijft synchroniseren vóór de migratie', () async {
    final paths = <String>[];
    final cloud = Cloud(
      project,
      transport: MockClient((request) async {
        paths.add(request.url.path);
        if (paths.length == 1) return Response('{"code":"PGRST202"}', 404);
        return Response('{"unchanged":true}', 200);
      }),
    )..expires = 4102444800;
    for (var i = 0; i < 2; i++) {
      expect((await cloud.call('read', {}))['unchanged'], true);
    }
    expect(paths, [
      '/rest/v1/rpc/kleintje_sync',
      '/rest/v1/rpc/reintje_sync',
      '/rest/v1/rpc/reintje_sync',
    ]);
  });
  testWidgets('Zorg toont de QR-scanner en eenmalige projectinstellingen', (
    tester,
  ) async {
    await tester.pumpWidget(Kleintje(storage: Memory()));
    await tester.pumpAndSettle();
    for (final label in ['Zorg', 'Samen zorgen']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(find.text('QR-code scannen'), findsOneWidget);
    expect(find.text('Uitnodiging plakken'), findsOneWidget);
    await tester.tap(find.text('Gezin starten'));
    await tester.pumpAndSettle();
    expect(find.text('Publishable key'), findsOneWidget);
    for (final preset in [
      const String.fromEnvironment('KLEINTJE_PROJECT_URL'),
      const String.fromEnvironment('KLEINTJE_PROJECT_KEY'),
    ]) {
      if (preset.isNotEmpty) expect(find.text(preset), findsOneWidget);
    }
  });
}
