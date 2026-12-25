import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class Project {
  final String url, key;
  Project(String input, String api)
    : url = input.trim().toLowerCase().replaceFirst(RegExp(r'/$'), ''),
      key = api.trim() {
    if (!RegExp(r'^https://[a-z0-9-]{8,50}\.supabase\.co$').hasMatch(url))
      throw 'Gebruik de Project URL van Supabase, inclusief https://.';
    if (!RegExp(r'^sb_publishable_[a-zA-Z0-9_-]{12,150}$').hasMatch(key))
      throw 'Kopieer uitsluitend de publishable key die begint met sb_publishable_.';
  }
  Map<String, dynamic> toJson() => {'url': url, 'key': key};
  String invitation(String code) =>
      jsonEncode({'reintje': 2, ...toJson(), 'code': code});
  static (Project, String) parse(String raw) {
    try {
      final d = jsonDecode(raw.trim());
      if (d['reintje'] == 2 &&
          RegExp(
            r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
          ).hasMatch(d['code'])) {
        return (Project(d['url'], d['key']), d['code'] as String);
      }
    } catch (_) {}
    throw 'Geen geldige uitnodiging. Scan de QR-code in Kleintje of plak de volledige uitnodiging.';
  }
}

class Cloud {
  static const vault = FlutterSecureStorage();
  static const sessionKey = 'reintje.session.v2';
  final Project project;
  final http.Client client;
  String _access = '', _refresh = '';
  int expires = 0;
  String _rpc = '/rest/v1/rpc/kleintje_sync';
  Cloud(this.project, {http.Client? transport})
    : client = transport ?? http.Client();
  static Future<Cloud?> restore() async {
    final raw = await vault.read(key: sessionKey);
    if (raw == null) return null;
    final d = jsonDecode(raw);
    return Cloud(Project(d['url'], d['key'])).._refresh = d['refresh'];
  }

  static Future<void> clear() => vault.delete(key: sessionKey);
  Future<http.Response> post(String path, Map body, {bool auth = false}) async {
    final req = http.Request('POST', Uri.parse('${project.url}$path'))
      ..followRedirects = false
      ..headers.addAll({
        'apikey': project.key,
        'content-type': 'application/json',
        if (auth) 'Authorization': 'Bearer $_access',
      })
      ..body = jsonEncode(body);
    return client
        .send(req)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 15));
  }

  Future<void> login({bool first = false}) async {
    if (!first && _refresh.isEmpty)
      throw 'Sessie ontbreekt. Vraag een nieuwe uitnodiging.';
    final r = await post(
      first ? '/auth/v1/signup' : '/auth/v1/token?grant_type=refresh_token',
      first ? {'data': {}} : {'refresh_token': _refresh},
    );
    if (r.statusCode == 429)
      throw 'Te veel aanmeldingen. Probeer het later opnieuw.';
    if (r.statusCode == 401)
      throw 'Controleer of de Project URL en publishable key bij elkaar horen.';
    if (r.statusCode >= 400)
      throw first
          ? 'Aanmelden mislukt. Controleer of Anonymous Sign-Ins aanstaat en of de projectsleutel klopt.'
          : 'Sessie vernieuwen mislukt. Controleer je verbinding en Supabase-project.';
    final d = jsonDecode(utf8.decode(r.bodyBytes));
    _access = d['access_token'];
    _refresh = d['refresh_token'];
    expires =
        DateTime.now().millisecondsSinceEpoch ~/ 1000 +
        (d['expires_in'] as int) -
        90;
    await vault.write(
      key: sessionKey,
      value: jsonEncode({...project.toJson(), 'refresh': _refresh}),
    );
  }

  Future<Map> call(String op, Map payload) async {
    if (DateTime.now().millisecondsSinceEpoch ~/ 1000 >= expires) await login();
    final args = {'op': op, 'payload': payload};
    Future<http.Response> send() async {
      final result = await post(_rpc, args, auth: true);
      // Een ouder project kan de nieuwe functie nog missen.
      if (result.statusCode == 404 &&
          _rpc.endsWith('/kleintje_sync') &&
          result.body.contains('PGRST202')) {
        const previous = '/rest/v1/rpc/reintje_sync';
        final retry = await post(previous, args, auth: true);
        if (retry.statusCode == 200) _rpc = previous;
        return retry;
      }
      return result;
    }

    var r = await send();
    if (r.statusCode == 401) {
      await login();
      r = await send();
    }
    if (r.statusCode == 404)
      throw 'De databasefunctie ontbreekt. Voer kleintje.sql uit in de SQL Editor.';
    final result = jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode != 200) {
      throw switch (result['message']) {
        'no_access' => 'Toegang verlopen of code ongeldig.',
        'bad_invite' =>
          'De uitnodiging is verlopen of al gebruikt. Vraag een nieuwe QR-code.',
        'conflict' =>
          'De andere ouder heeft iets gewijzigd. Controleer het dagboek en voer je wijziging opnieuw in.',
        'bad_log' =>
          'Controleer de invoer. Het dagboek mag maximaal 4 MB zijn.',
        _ =>
          'Supabase weigerde de aanvraag. Controleer de instellingen en voer de nieuwste SQL uit.',
      };
    }
    return result;
  }
}
