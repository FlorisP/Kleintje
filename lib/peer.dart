import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

class Peer {
  Peer({this.port = 39571});
  final int port;
  static final _random = Random.secure();
  static String generate() =>
      base64Url.encode(List.generate(32, (_) => _random.nextInt(256)));
  static Future<List<String>> addresses() async => [
    for (final network in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    ))
      for (final ip in network.addresses)
        if (private(ip.address)) ip.address,
  ];
  static bool private(String address) {
    final ip = InternetAddress.tryParse(address);
    if (ip == null || ip.type != InternetAddressType.IPv4) return false;
    final b = ip.rawAddress;
    return b[0] == 10 ||
        b[0] == 192 && b[1] == 168 ||
        b[0] == 172 && b[1] >= 16 && b[1] <= 31 ||
        b[0] == 100 && b[1] >= 64 && b[1] < 128 ||
        ip.isLoopback;
  }

  final cipher = AesGcm.with256bits();
  final sockets = <Socket>{};
  ServerSocket? listener;
  Timer? timer;
  int epoch = 0;
  bool pending = false;
  late SecretKey secret;
  late String host;
  late Map Function() data;
  late void Function(Map) receive;
  Future<void> start(
    String key,
    String address,
    Map Function() snapshot,
    void Function(Map) apply,
  ) async {
    stop();
    secret = SecretKey(base64Url.decode(key));
    host = address;
    data = snapshot;
    receive = apply;
    final run = epoch;
    if (host.isEmpty) {
      final server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
      if (run != epoch) {
        await server.close();
        return;
      }
      listener = server;
      server.listen((s) {
        if (sockets.length >= 4 || !private(s.remoteAddress.address)) {
          s.destroy();
          return;
        }
        exchange(s, true, run);
      }, onError: (_) {});
    } else {
      if (!private(host)) throw const FormatException();
      timer = Timer.periodic(const Duration(seconds: 5), (_) => sync());
      sync();
    }
  }

  Future<void> sync() async {
    if (pending || host.isEmpty) return;
    final run = epoch;
    pending = true;
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 3),
      );
      if (run != epoch) {
        socket.destroy();
        return;
      }
      await exchange(socket, false, run);
    } on SocketException {
    } finally {
      if (run == epoch) pending = false;
    }
  }

  Future<void> exchange(Socket socket, bool server, int run) async {
    sockets.add(socket);
    final timeout = Timer(const Duration(seconds: 12), socket.destroy);
    var bytes = 0;
    final lines = StreamIterator(
      socket
          .map((chunk) {
            bytes += chunk.length;
            if (bytes > 6000000) throw const FormatException();
            return chunk as List<int>;
          })
          .transform(utf8.decoder)
          .transform(const LineSplitter()),
    );
    Future<String> read() async {
      if (!await lines.moveNext() || run != epoch)
        throw const FormatException();
      return lines.current;
    }

    Future<void> send(String purpose, Map map) async {
      final box = await cipher.encrypt(
        utf8.encode(jsonEncode(map)),
        secretKey: secret,
        aad: utf8.encode(purpose),
      );
      socket.writeln(base64.encode(box.concatenation()));
      await socket.flush();
    }

    Future<Map> open(String purpose) async {
      final box = SecretBox.fromConcatenation(
        base64.decode(await read()),
        nonceLength: 12,
        macLength: 16,
      );
      final decoded = await cipher.decrypt(
        box,
        secretKey: secret,
        aad: utf8.encode(purpose),
      );
      if (run != epoch) throw const FormatException();
      return jsonDecode(utf8.decode(decoded));
    }

    try {
      if (server) {
        final challenge = generate();
        socket.writeln(challenge);
        final request = await open('request/$challenge');
        receive(request['data']);
        await send('response/${request["challenge"]}', data());
      } else {
        final challenge = generate();
        final nonce = await read();
        if (nonce.length != 44) throw const FormatException();
        await send('request/$nonce', {'challenge': challenge, 'data': data()});
        receive(await open('response/$challenge'));
      }
    } catch (_) {
      // Never apply unauthenticated or incomplete responses.
    } finally {
      timeout.cancel();
      sockets.remove(socket);
      await lines.cancel();
      socket.destroy();
    }
  }

  void stop() {
    epoch++;
    pending = false;
    timer?.cancel();
    listener?.close();
    listener = null;
    for (final socket in sockets) {
      socket.destroy();
    }
    sockets.clear();
  }
}
