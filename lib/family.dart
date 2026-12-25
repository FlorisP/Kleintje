import 'dart:convert';
import 'cloud.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class Family {
  Cloud? cloud;
  String server = '';
  String key = '';
  String role = '';
  int revision = -1;
  DateTime? until;
  bool get guest => role == 'guest';
  bool get owner => role == 'owner';
  bool get linked => key.isNotEmpty;

  Future<Map> call(String path, {Map? body, String? token}) async {
    if (cloud != null) return cloud!.call(path, body ?? {});
    final endpoint = server.isEmpty
        ? const String.fromEnvironment('KLEINTJE_SERVER')
        : server;
    if (!kIsWeb && !endpoint.startsWith('https://'))
      throw 'Deze installatie heeft geen gezinsserver.';
    final uri = (kIsWeb ? Uri.base : Uri.parse(endpoint)).resolve('/api/$path');
    final response = await http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer ${token ?? key}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body ?? {}),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 403) throw 'Toegang verlopen of code ongeldig.';
    if (response.statusCode == 409)
      throw 'Er is intussen iets gewijzigd. Controleer het dagboek en voer je wijziging opnieuw in.';
    if (response.statusCode != 200)
      throw 'Wijziging geweigerd. Controleer de registratie.';
    return jsonDecode(response.body);
  }
}
