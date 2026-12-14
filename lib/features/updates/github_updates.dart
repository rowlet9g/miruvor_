import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

class UpdateError implements Exception {
  const UpdateError(this.message);
  final String message;
}

class AndroidRelease {
  const AndroidRelease(
      this.name, this.code, this.preview, this.size, this.hash);

  final String name;
  final int code;
  final bool preview;
  final int size;
  final String hash;

  File fileIn(Directory directory) => File('${directory.path}/$code.apk');
}

class GitHubUpdates {
  GitHubUpdates(this.client);
  final http.Client client;

  static const _repo = 'rowlet9g/miruvor_';
  static const _invalid = UpdateError('배포 파일 정보가 올바르지 않습니다. 나중에 다시 확인해 주세요.');
  static final _tag = RegExp(r'^v(\d+)\.(\d+)\.(\d+)$');
  static const _timeout = Duration(seconds: 30);

  // Construct URLs ourselves. Never send the label client's credentials to GitHub.
  Uri _asset(String tag, String name) =>
      Uri.https('github.com', '/$_repo/releases/download/$tag/$name');

  Future<http.ByteStream> _get(Uri uri) async {
    final request = http.Request('GET', uri)
      ..headers['User-Agent'] = 'Miruvor-Android';
    final response = await client.send(request).timeout(_timeout);
    if (response.statusCode != 200) {
      await response.stream.listen(null).cancel();
      if (response.statusCode == 403 || response.statusCode == 429) {
        throw const UpdateError('GitHub 요청이 제한되었습니다. 잠시 후 다시 확인해 주세요.');
      }
      throw const UpdateError('GitHub에서 배포 파일을 찾을 수 없습니다. 나중에 다시 시도해 주세요.');
    }
    return response.stream;
  }

  Future<dynamic> _json(Uri uri, int maxBytes) async {
    final bytes = <int>[];
    await for (final chunk in (await _get(uri)).timeout(_timeout)) {
      if (bytes.length + chunk.length > maxBytes) throw _invalid;
      bytes.addAll(chunk);
    }
    return jsonDecode(utf8.decode(bytes));
  }

  // GitHub's /latest omits prereleases, including Miruvor's first Android APK.
  Future<AndroidRelease> latest() async {
    final releases = await _json(
      Uri.https(
          'api.github.com', '/repos/$_repo/releases', {'per_page': '100'}),
      8 << 20,
    );
    if (releases is! List) throw _invalid;
    Map? best;
    for (final item in releases.whereType<Map>()) {
      final tag = item['tag_name'];
      if (item['draft'] != false || tag is! String || !_tag.hasMatch(tag)) {
        continue;
      }
      if (best == null || _newer(tag, best['tag_name'])) best = item;
    }
    if (best == null) throw const UpdateError('공개된 Android 버전이 없습니다.');
    final String tag = best['tag_name'];
    final name = tag.substring(1);
    final assets = best['assets'];
    if (assets is! List || best['prerelease'] is! bool) throw _invalid;
    Map asset(String filename) => assets.whereType<Map>().firstWhere(
          (a) => a['name'] == filename,
          orElse: () => throw _invalid,
        );

    const manifest = 'release-manifest.json';
    asset(manifest);
    final data = await _json(_asset(tag, manifest), 64 << 10);
    if (data is! Map ||
        data['versionName'] != name ||
        data['releaseTag'] != tag ||
        data['android'] is! Map ||
        data['android']['applicationId'] != 'com.example.miruvor' ||
        data['android']['debuggable'] != false ||
        data['artifact'] is! Map) {
      throw _invalid;
    }
    final code = data['versionCode'];
    final artifact = data['artifact'];
    final filename = 'miruvor-$name-android.apk';
    final apk = asset(filename);
    final size = artifact['sizeBytes'];
    final hash = artifact['sha256'];
    if (code is! int ||
        code <= 0 ||
        code > 2100000000 ||
        artifact['name'] != filename ||
        size is! int ||
        size <= 0 ||
        size > 256 << 20 ||
        size != apk['size'] ||
        hash is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
        (apk['digest'] != null && apk['digest'] != 'sha256:$hash')) {
      throw _invalid;
    }
    return AndroidRelease(name, code, best['prerelease'], size, hash);
  }

  bool _newer(String a, String b) {
    final left = _tag.firstMatch(a)!;
    final right = _tag.firstMatch(b)!;
    for (var i = 1; i <= 3; i++) {
      final delta = int.parse(left[i]!) - int.parse(right[i]!);
      if (delta != 0) return delta > 0;
    }
    return false;
  }

  Future<void> download(AndroidRelease release, Directory directory,
      void Function(double) progress) async {
    await directory.create(recursive: true);
    final target = release.fileIn(directory);
    final scratch = await directory.createTemp('download-');
    final tmp = File('${scratch.path}/update.part');
    const corrupt = UpdateError('설치 파일 검증에 실패했습니다. 다시 다운로드해 주세요.');
    try {
      final name = release.name;
      final stream = await _get(_asset('v$name', 'miruvor-$name-android.apk'));
      var received = 0;
      final sink = await tmp.open(mode: FileMode.write);
      try {
        await for (final chunk in stream.timeout(_timeout)) {
          received += chunk.length;
          if (received > release.size) throw corrupt;
          await sink.writeFrom(chunk);
          progress(received / release.size);
        }
      } finally {
        await sink.close();
      }
      if (received != release.size ||
          (await sha256.bind(tmp.openRead()).first).toString() !=
              release.hash) {
        throw corrupt;
      }
      await tmp.rename(target.path);
    } finally {
      await scratch.delete(recursive: true);
    }
  }
}
