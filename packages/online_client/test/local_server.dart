import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The real server from server/, running on this PC in its own process, with a clock the tests can move. With
/// CHESS_TEST_SERVER=node it is our own server (make it first: node node/build.mjs --test), else Cloudflare's runtime.
class LocalServer {
  LocalServer._(this._process, this.address);

  final Process _process;
  final Uri address;
  final _http = HttpClient();

  static Future<LocalServer> start() async {
    final own = Platform.environment['CHESS_TEST_SERVER'] == 'node';
    final data = own ? await Directory.systemTemp.createTemp('chess-server-') : null;
    final process = await Process.start(
      'node',
      own ? ['dist/test-server.mjs'] : ['tools/local.mjs', '--test', '--port', '0'],
      workingDirectory: '../../server',
      environment: {if (data != null) 'CHESS_DB': '${data.path}/chess.db', 'CHESS_PORT': '0'},
    );
    process.stderr.transform(utf8.decoder).listen(stderr.write);
    final lines = process.stdout.transform(utf8.decoder).transform(const LineSplitter()).asBroadcastStream();
    final ready = await lines
        .firstWhere((line) => line.startsWith('READY '))
        .timeout(const Duration(seconds: 40), onTimeout: () => throw StateError('The local server did not start'));
    return LocalServer._(process, Uri.parse(ready.substring(6)));
  }

  /// Moves the server's clock forward.
  Future<void> pass(Duration time) => _call('/test/pass?ms=${time.inMilliseconds}');
  Future<void> runAlarm(String gameId) => _call('/test/alarm?game=$gameId');

  /// Throws the game's object out of memory and cuts its connections, as a server restart does.
  Future<void> restart(String gameId) => _call('/test/restart?game=$gameId');

  Future<void> _call(String path) async {
    final response = await (await _http.postUrl(address.resolve(path))).close();
    await response.drain<void>();
    if (response.statusCode != 200) throw StateError('$path: ${response.statusCode}');
  }

  Future<void> stop() async {
    _http.close(force: true);
    await _process.stdin.close();
    await _process.exitCode.timeout(const Duration(seconds: 10), onTimeout: () => _process.kill() ? 0 : 1);
  }
}

/// A cable between one phone and the server that can be cut, blocked or left unplugged.
class Cable {
  Cable._(this._listener, this._server);

  final ServerSocket _listener;
  final Uri _server;
  final _ends = <Socket>{};

  /// Swallows what the phone sends, or what the server sends, without anybody noticing.
  bool losesUploads = false, losesDownloads = false;
  bool unplugged = false;
  int connections = 0;

  Uri get address => Uri.parse('http://127.0.0.1:${_listener.port}');

  static Future<Cable> to(Uri server) async {
    final cable = Cable._(await ServerSocket.bind('127.0.0.1', 0), server);
    cable._listener.listen(cable._connect);
    return cable;
  }

  Future<void> _connect(Socket phone) async {
    if (unplugged) return phone.destroy();
    connections++;
    final server = await Socket.connect(_server.host, _server.port);
    _ends.addAll([phone, server]);
    void end() {
      for (final socket in [phone, server]) {
        _ends.remove(socket);
        socket.destroy();
      }
    }

    var open = 2;
    void join(Socket from, Socket to, bool Function() loses) {
      to.done.ignore();
      from.listen(
        (data) => loses() ? null : to.add(data),
        onError: (Object _) => end(),
        // What was said before hanging up still arrives, as on a real network.
        onDone: () => --open == 0 ? end() : to.close().ignore(),
      );
    }

    join(phone, server, () => losesUploads);
    join(server, phone, () => losesDownloads);
  }

  void cut() {
    for (final socket in [..._ends]) {
      socket.destroy();
    }
    _ends.clear();
  }

  void plugIn() => unplugged = losesUploads = losesDownloads = false;

  Future<void> remove() async {
    cut();
    await _listener.close();
  }
}
