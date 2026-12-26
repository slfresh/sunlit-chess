import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:game_app/game_app.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class AndroidPhone implements Phone {
  static const _channel = MethodChannel('chess/phone');

  @override
  Future<void> share(String text) => _channel.invokeMethod('share', text);
  @override
  Future<bool> open(Uri page) async => await _channel.invokeMethod<bool>('open', '$page') ?? false;
  @override
  Future<void> keepAwake(bool on) => WakelockPlus.toggle(enable: on);
  @override
  Future<Uri?> takeLink() async => switch (await _channel.invokeMethod<String>('takeLink')) {
    null => null,
    final link => Uri.tryParse(link),
  };
  @override
  set onLink(VoidCallback? listener) => _channel.setMethodCallHandler(
    listener == null
        ? null
        : (call) async {
            if (call.method == 'link') listener();
          },
  );
}

class PhoneSecrets implements SecretStore {
  const PhoneSecrets();

  // A key that cannot be read once must not silently cost the player: only giving up on it clears the store.
  static const _storage = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));

  @override
  Future<String?> read(String name) => _storage.read(key: name);
  @override
  Future<void> write(String name, String value) => _storage.write(key: name, value: value);
  @override
  Future<void> delete(String name) => _storage.delete(key: name, aOptions: const AndroidOptions(resetOnError: true));
}
