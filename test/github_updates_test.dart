import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miruvor/features/updates/github_updates.dart';
import 'package:miruvor/features/updates/update_page.dart';

const _bytes = [1, 2, 3, 4];
final _hash = sha256.convert(_bytes).toString();

Map<String, dynamic> _item(String version) => {
      'tag_name': 'v$version',
      'prerelease': true,
      'draft': false,
      'assets': [
        {'name': 'release-manifest.json'},
        {
          'name': 'miruvor-$version-android.apk',
          'size': _bytes.length,
          'digest': 'sha256:$_hash',
        }
      ]
    };

Map<String, dynamic> _manifest() => {
      'versionName': '0.2.10',
      'versionCode': 13,
      'releaseTag': 'v0.2.10',
      'android': {'applicationId': 'com.example.miruvor', 'debuggable': false},
      'artifact': {
        'name': 'miruvor-0.2.10-android.apk',
        'sizeBytes': _bytes.length,
        'sha256': _hash
      },
    };

MockClient _mock({Map? manifest, List<int> bytes = _bytes}) =>
    MockClient((request) async {
      expect(request.headers.containsKey('Authorization'), isFalse);
      final url = request.url;
      expect(url.scheme, 'https');
      if (url.host == 'api.github.com') {
        expect(url.path, '/repos/rowlet9g/miruvor_/releases');
        return http.Response(
            jsonEncode([
              _item('0.2.9'),
              _item('0.3.0')..['draft'] = true,
              _item('0.2.10'),
              _item('other'),
            ]),
            200);
      }
      expect(url.host, 'github.com');
      expect(url.path,
          startsWith('/rowlet9g/miruvor_/releases/download/v0.2.10/'));
      if (url.path.endsWith('/release-manifest.json')) {
        return http.Response(jsonEncode(manifest ?? _manifest()), 200);
      }
      expect(url.pathSegments.last, 'miruvor-0.2.10-android.apk');
      return http.Response.bytes(bytes, 200);
    });

class _TestUpdates extends GitHubUpdates {
  _TestUpdates() : super(_mock());
  int downloads = 0;

  @override
  Future<AndroidRelease> latest() async =>
      AndroidRelease('0.2.10', 13, true, _bytes.length, _hash);

  @override
  Future<void> download(AndroidRelease release, Directory directory,
      void Function(double) progress) async {
    downloads++;
    progress(1);
  }
}

void main() {
  test('Selects numeric latest public prerelease without sending secrets',
      () async {
    final release = await GitHubUpdates(_mock()).latest();
    expect(release.name, '0.2.10');
    expect(release.code, 13);
    expect(release.preview, isTrue);
  });

  test('Mismatched metadata cannot lead to installation', () async {
    for (final data in [
      _manifest()..['android']['applicationId'] = 'com.example.other',
      _manifest()..['android']['debuggable'] = true,
      _manifest()..['releaseTag'] = 'v0.2.8',
      _manifest()..['artifact']['name'] = '../another.apk',
      _manifest()..['artifact']['sha256'] = '0' * 64,
      _manifest()..['versionCode'] = -1,
    ]) {
      await expectLater(GitHubUpdates(_mock(manifest: data)).latest(),
          throwsA(isA<UpdateError>()));
    }
  });

  test('Rate limits are not mistaken for no available update', () async {
    final updates =
        GitHubUpdates(MockClient((_) async => http.Response('', 403)));
    await expectLater(updates.latest(), throwsA(isA<UpdateError>()));
  });

  test('Download checks size and hash before exposing the APK', () async {
    final dir = await Directory.systemTemp.createTemp('miruvor-updates');
    addTearDown(() => dir.delete(recursive: true));
    for (final bytes in [
      [1],
      [1, 2, 3, 4, 5],
      [4, 3, 2, 1]
    ]) {
      final updates = GitHubUpdates(_mock(bytes: bytes));
      await expectLater(updates.download(await updates.latest(), dir, (_) {}),
          throwsA(isA<UpdateError>()));
      expect(dir.listSync(), isEmpty);
    }
    final updates = GitHubUpdates(_mock());
    final release = await updates.latest();
    final progress = <double>[];
    await updates.download(release, dir, progress.add);
    expect(progress.last, 1);
    expect(await release.fileIn(dir).readAsBytes(), _bytes);
  });

  testWidgets(
      'Permission round trip reuses the download and does not claim installation',
      (tester) async {
    const channel = MethodChannel('miruvor/updates');
    final messenger = tester.binding.defaultBinaryMessenger;
    var attempts = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'installed') {
        return {'name': 'local', 'code': 12, 'directory': '/unused'};
      }
      expect(call.method, 'install');
      expect(call.arguments, {'name': '0.2.10', 'code': 13});
      return ++attempts > 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final updates = _TestUpdates();
    await tester.pumpWidget(MaterialApp(home: UpdatePage(updates: updates)));
    await tester.pumpAndSettle();
    expect(updates.downloads, 0);
    await tester.tap(find.text('업데이트 다운로드'));
    await tester.pumpAndSettle();
    expect(attempts, 0);
    await tester.tap(find.text('업데이트 설치'));
    await tester.pumpAndSettle();
    expect(find.textContaining('설정에서 Miruvor'), findsOneWidget);
    await tester.tap(find.text('업데이트 설치'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Android 설치 화면'), findsOneWidget);
    expect(updates.downloads, 1);
    expect(attempts, 2);
  });

  for (final code in [12, 13, 14]) {
    testWidgets('Only allow upgrades from a lower versionCode ($code)',
        (tester) async {
      const channel = MethodChannel('miruvor/updates');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'installed');
        return {'name': 'local', 'code': code, 'directory': '/unused'};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester
          .pumpWidget(MaterialApp(home: UpdatePage(updates: _TestUpdates())));
      await tester.pumpAndSettle();
      expect(find.textContaining('현재 버전  local'), findsOneWidget);
      expect(find.text('업데이트 다운로드'), code < 13 ? findsOneWidget : findsNothing);
      expect(find.textContaining('새로운 업데이트가 없습니다'),
          code < 13 ? findsNothing : findsOneWidget);
    });
  }
}
