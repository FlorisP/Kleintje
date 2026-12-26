import 'dart:convert';
import 'log.dart';

/// Two parent replicas. Independent registrations are a set with permanent
/// deletion markers. Related scalar values (e.g. bottle and sip) move together.
class Replica {
  final Map<String, int> versions;
  final Set<String> removed;
  Replica() : versions = {}, removed = {};
  Replica.read(Map json)
    : versions = Map<String, int>.from(json['versions']),
      removed = Set<String>.from(json['removed']);
  Map toJson() => {'versions': versions, 'removed': removed.toList()..sort()};
  static const fields = {
    'sleep': ['asleep', 'sleepNote', 'sleepType'],
    'bottle': ['made', 'sip', 'pickedMl', 'bottleNote'],
    'note': ['note'],
    'goal': ['goal'],
  };
  static String id(dynamic value) => value['uid'] ?? jsonEncode(value);
  void track(String before, String after, int time) {
    final a = jsonDecode(before), b = jsonDecode(after);
    for (final field in fields.entries) {
      if (field.value.any((key) => a[key] != b[key]))
        versions[field.key] = time;
    }
    for (final key in ['entries', 'stock']) {
      final keep = (b[key] as List).map(id).toSet();
      for (final item in a[key]) {
        if (!keep.contains(id(item))) removed.add(id(item));
      }
    }
  }

  String combine(Log local, Map remote) {
    final a = jsonDecode(local.save()),
        b = jsonDecode(Log.read(jsonEncode(remote['log'])).save());
    final other = Replica.read(remote['replica']);
    removed.addAll(other.removed);
    for (final field in fields.entries) {
      final name = field.key;
      final t = versions[name] ?? 0, u = other.versions[name] ?? 0;
      String values(Map m) => jsonEncode(field.value.map((k) => m[k]).toList());
      if (u > t || u == t && values(b).compareTo(values(a)) > 0) {
        versions[name] = u;
        for (final key in field.value) {
          a[key] = b[key];
        }
      }
    }
    for (final key in ['entries', 'stock']) {
      final items = {
        for (final item in [...a[key], ...b[key]])
          if (!removed.contains(id(item))) id(item): item,
      };
      a[key] = items.values.toList()..sort((x, y) => id(x).compareTo(id(y)));
    }
    return jsonEncode(a);
  }
}
