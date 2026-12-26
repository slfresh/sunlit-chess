import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart';

import 'online_error.dart';
import 'online_game.dart';
import 'online_state.dart';

/// Who this phone is online. Keep it in secure storage: [secret] is the only key to the player.
class OnlineIdentity {
  const OnlineIdentity({required this.playerId, required this.secret, required this.deletionCode});

  factory OnlineIdentity.fromJson(Map<String, Object?> json) => OnlineIdentity(
    playerId: json['playerId'] as String,
    secret: json['secret'] as String,
    deletionCode: json['deletionCode'] as String,
  );

  final String playerId, secret;

  /// Deletes everything from the web page, without the app. Show it in the settings.
  final String deletionCode;

  Map<String, Object?> toJson() => {'playerId': playerId, 'secret': secret, 'deletionCode': deletionCode};

  /// The header that signs a request.
  Map<String, String> get authorization => {'authorization': 'Bearer $playerId.$secret'};

  @override
  String toString() => 'OnlineIdentity(hidden)';
}

class CreatedInvite {
  const CreatedInvite({required this.gameId, required this.link, required this.expiresAt});

  /// Also the code a friend can type.
  final String gameId;
  final Uri link;
  final DateTime expiresAt;
}

class InvitePreview {
  const InvitePreview({required this.from, required this.time, required this.side, required this.expiresAt});
  final OnlinePlayer from;
  final OnlineTime time;

  /// The side the friend who joins would play.
  final Side side;
  final DateTime expiresAt;
}

/// The invite code in a typed code, a pasted link or the whole pasted invite, or null if there is none. A text field with
/// one line takes the line break out of the invite, so the next word may follow the link without a space.
String? readInviteCode(String text) {
  const code8 = '([A-Za-z0-9]{4}-?[A-Za-z0-9]{4})';
  final found = RegExp('/i/$code8').firstMatch(text) ?? RegExp(':\\s*$code8\\s*\$').firstMatch(text);
  final code = (found?.group(1) ?? text).toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^[2-9A-HJKMNP-Z]{8}$').hasMatch(code) ? code : null;
}

/// The invite code in a link to the pages of [server], or null when the link is something else.
String? inviteCodeOf(Uri link, Uri server) {
  final ours = link.scheme == server.scheme && link.host == server.host && link.port == server.port;
  return ours && link.pathSegments.length == 2 && link.pathSegments.first == 'i'
      ? readInviteCode(link.pathSegments.last)
      : null;
}

final _random = Random.secure();

/// A new id for a request or a command.
String newRequestId() => List.generate(24, (_) => _random.nextInt(16).toRadixString(16)).join();

/// Everything outside a live game. Every method throws [OnlineException].
class OnlineApi {
  /// [server] must be https, except on this device itself (for tests and development).
  OnlineApi(this.server, {this.timeout = const Duration(seconds: 10), this.timings = const OnlineTimings()}) {
    final local = server.host == 'localhost' || server.host == '127.0.0.1';
    if (!server.isScheme('https') && !(server.isScheme('http') && local)) {
      throw ArgumentError.value(server, 'server', 'must be https');
    }
  }

  final Uri server;
  final Duration timeout;
  final OnlineTimings timings;
  bool _closed = false;
  late final HttpClient _http = HttpClient()..connectionTimeout = timeout;

  /// Makes a new online player. [name] and [avatar] come from `onlineNames` and `onlineAvatars`.
  Future<OnlineIdentity> createGuest({required String name, required String avatar}) async =>
      OnlineIdentity.fromJson(await _send('POST', '/v1/guests', body: {'name': name, 'avatar': avatar}, tries: 1));

  /// Changes how you appear in games you start or join from now on.
  Future<void> updateProfile(OnlineIdentity me, {required String name, required String avatar}) =>
      _send('PUT', '/v1/me', me: me, body: {'name': name, 'avatar': avatar});

  /// [side] is yours; null lets the server choose.
  Future<CreatedInvite> createInvite(OnlineIdentity me, {required OnlineTime time, Side? side}) async {
    final json = await _send(
      'POST',
      '/v1/games',
      me: me,
      body: {
        'id': newRequestId(),
        'time': {'initialMs': time.initial.inMilliseconds, 'incrementMs': time.increment.inMilliseconds},
        'side': side?.name ?? 'random',
      },
    );
    return CreatedInvite(
      gameId: json['gameId'] as String,
      link: Uri.parse(json['link'] as String),
      expiresAt: GameSnapshotReader.readDate(json['expiresAt'])!,
    );
  }

  Future<InvitePreview> lookUpInvite(OnlineIdentity me, String code) async {
    final json = await _send('GET', '/v1/invites/${_code(code)}', me: me);
    final from = json['from'] as Map<String, Object?>;
    return InvitePreview(
      from: OnlinePlayer(name: from['name'] as String, avatar: from['avatar'] as String),
      time: GameSnapshotReader.readTime(json['time'] as Map<String, Object?>),
      side: GameSnapshotReader.readSide(json['side'])!,
      expiresAt: GameSnapshotReader.readDate(json['expiresAt'])!,
    );
  }

  /// Joins and returns the game id for [openGame].
  Future<String> joinInvite(OnlineIdentity me, String code) async =>
      (await _send('POST', '/v1/invites/${_code(code)}/join', me: me))['gameId'] as String;

  /// Takes back an invite, or leaves a game that has not started. Fine if it is gone already. With [onlyOpen] a friend who has
  /// joined already is not thrown out: then it throws [OnlineError.alreadyStarted].
  Future<void> cancelInvite(OnlineIdentity me, String gameId, {bool onlyOpen = false}) => _unless(
    OnlineError.notFound,
    _send('DELETE', '/v1/games/${_code(gameId)}${onlyOpen ? '?only=open' : ''}', me: me),
  );

  /// Deletes everything the server has about this player. The identity is useless afterwards, so throw it away.
  Future<void> deleteMyData(OnlineIdentity me) => _unless(OnlineError.unauthorized, _send('DELETE', '/v1/me', me: me));

  /// The same with only the deletion code. [OnlineError.notFound] means it is wrong or was used before.
  Future<void> deleteWithCode(String deletionCode) =>
      _send('POST', '/v1/delete', body: {'deletionCode': deletionCode}, tries: 1);

  /// Opens a live game, new or running. Call [OnlineGame.close] when leaving it.
  OnlineGame openGame(OnlineIdentity me, String gameId) =>
      OnlineGame(server: server, identity: me, gameId: _code(gameId), timings: timings);

  /// Requests that are still under way fail with [OnlineError.closed] or [OnlineError.offline]. Open games go on.
  void close() {
    _closed = true;
    _http.close(force: true);
  }

  String _code(String text) => readInviteCode(text) ?? (throw const OnlineException(OnlineError.notFound));

  Future<void> _unless(OnlineError expected, Future<void> request) async {
    try {
      await request;
    } on OnlineException catch (e) {
      if (e.error != expected) rethrow;
    }
  }

  /// Requests that can be repeated safely are tried again when the network or the server fails.
  Future<Map<String, Object?>> _send(
    String method,
    String path, {
    OnlineIdentity? me,
    Object? body,
    int tries = 3,
  }) async {
    for (var attempt = 1; ; attempt++) {
      if (_closed) throw const OnlineException(OnlineError.closed);
      try {
        return await _sendOnce(method, path, me, body).timeout(timeout);
      } on OnlineException catch (e) {
        if (e.error != OnlineError.unavailable || attempt >= tries) rethrow;
      } on Exception {
        // No network, a broken connection, no answer in time, or an answer that is not ours.
        if (attempt >= tries) throw const OnlineException(OnlineError.offline);
      }
      await Future<void>.delayed(timings.wait(attempt - 1));
    }
  }

  Future<Map<String, Object?>> _sendOnce(String method, String path, OnlineIdentity? me, Object? body) async {
    final request = await _http.openUrl(method, server.resolve(path));
    request.followRedirects = false;
    me?.authorization.forEach(request.headers.set);
    if (body != null) {
      final bytes = utf8.encode(jsonEncode(body));
      request.headers.contentType = ContentType.json;
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    if (response.statusCode >= 500) throw const OnlineException(OnlineError.unavailable);
    final json = jsonDecode(text);
    if (json is! Map<String, Object?>) throw const FormatException('Not an object');
    if (response.statusCode >= 300) throw OnlineException(OnlineError.fromCode(json['error']));
    return json;
  }
}
