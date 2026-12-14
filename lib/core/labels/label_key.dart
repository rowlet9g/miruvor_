import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class LabelKey {
  static const _key = 'miruvor.openai.label';
  static const _storage = FlutterSecureStorage(
    iOptions:
        IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device),
  );

  static Future<String?> read() => _storage.read(key: _key);
  static Future<bool> exists() => _storage.containsKey(key: _key);
  static Future<void> save(String value) =>
      _storage.write(key: _key, value: value.trim());
  static Future<void> delete() => _storage.delete(key: _key);
}
