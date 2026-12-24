class Peer {
  static Future<List<String>> addresses() async => [];
  static String generate() => throw UnsupportedError('Android');
  Future<void> start(
    String key,
    String host,
    Map Function() data,
    void Function(Map) receive,
  ) async {}
  void stop() {}
  void sync() {}
}
