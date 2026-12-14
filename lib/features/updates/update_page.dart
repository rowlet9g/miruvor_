import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:miruvor/features/updates/github_updates.dart';

class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key, this.updates});
  final GitHubUpdates? updates;

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

enum _Step { check, download, install }

class _UpdatePageState extends State<UpdatePage> {
  static const _channel = MethodChannel('miruvor/updates');
  late final GitHubUpdates _updates;
  late Directory _directory;
  String? _current;
  AndroidRelease? _release;
  _Step _step = _Step.check;
  bool _busy = false;
  double _progress = 0;
  String? _message;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _updates = widget.updates ?? GitHubUpdates(http.Client());
    _run();
  }

  @override
  void dispose() {
    _updates.client.close();
    super.dispose();
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _error = false;
      _progress = 0;
    });
    try {
      switch (_step) {
        case _Step.check:
          final installed =
              (await _channel.invokeMapMethod<String, dynamic>('installed'))!;
          if (!mounted) return;
          _directory = Directory(installed['directory']);
          setState(() {
            _current = "${installed['name']} (빌드 ${installed['code']})";
          });
          final release = await _updates.latest();
          if (!mounted) return;
          _release = release;
          if (release.code > installed['code']) {
            _step = _Step.download;
          } else {
            _message = '설치된 버전보다 새로운 업데이트가 없습니다.';
          }
        case _Step.download:
          await _updates.download(_release!, _directory, (progress) {
            if (mounted && (progress - _progress >= .01 || progress == 1)) {
              setState(() => _progress = progress);
            }
          });
          _step = _Step.install;
          _message =
              '다운로드와 파일 검증이 끝났습니다. 설치 권한을 요청받으면 ‘이 출처 허용’을 켜고 돌아와 설치를 다시 눌러 주세요.';
        case _Step.install:
          final opened = await _channel.invokeMethod<bool>('install', {
            'name': _release!.name,
            'code': _release!.code,
          });
          _message = opened == true
              ? 'Android 설치 화면에서 업데이트를 확인해 주세요. 취소했다면 다시 설치할 수 있습니다.'
              : '설정에서 Miruvor의 ‘이 출처 허용’을 켠 후 돌아와 업데이트 설치를 다시 눌러 주세요.';
      }
    } on UpdateError catch (e) {
      _error = true;
      _message = e.message;
    } on PlatformException catch (e) {
      _error = true;
      if (e.code == 'invalid') {
        _step = _Step.download;
        _message = '파일, 앱 버전 또는 서명을 확인할 수 없습니다. 기존 앱을 삭제하지 마세요.';
      } else {
        _message = 'Android 설치 기능을 열 수 없습니다. 기기의 앱 설치 설정을 확인해 주세요.';
      }
    } on FileSystemException {
      _error = true;
      _message = '파일을 저장할 수 없습니다. 남은 저장 공간을 확인해 주세요.';
    } catch (_) {
      _error = true;
      _message = '업데이트를 확인하거나 받을 수 없습니다. 인터넷 연결을 확인하고 다시 시도해 주세요.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final release = _release;
    final label = switch (_step) {
      _Step.check => _busy ? '버전 확인 중…' : '업데이트 다시 확인',
      _Step.download => _busy
          ? (_progress == 1
              ? '파일 검증 중…'
              : '다운로드 중 ${(_progress * 100).floor()}%')
          : '업데이트 다운로드',
      _Step.install => _busy ? '서명 확인 중…' : '업데이트 설치',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('앱 업데이트')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Miruvor', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 8),
          if (_current != null) Text('현재 버전  $_current'),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('GitHub Releases', style: theme.textTheme.titleMedium),
                  if (release != null) ...[
                    const SizedBox(height: 8),
                    Text('공개 버전  ${release.name} (빌드 ${release.code})'),
                    if (release.preview) const Text('사전 릴리스 · 정식 출시 전 버전입니다.'),
                    if (_step != _Step.check)
                      Text(
                          'Android APK · ${(release.size / 1048576).toStringAsFixed(1)} MB'),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 16),
                    Text(_message!,
                        style: _error
                            ? TextStyle(color: theme.colorScheme.error)
                            : null),
                  ],
                  const SizedBox(height: 16),
                  if (_busy) ...[
                    LinearProgressIndicator(
                        value: _step == _Step.download && _progress < 1
                            ? _progress
                            : null),
                    const SizedBox(height: 12),
                  ],
                  FilledButton(
                      onPressed: _busy ? null : _run, child: Text(label)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
              'rowlet9g/miruvor_ · 공개 릴리스와 사전 릴리스를 확인합니다. 설치가 끝날 때까지 기존 앱을 삭제하지 마세요.',
              style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
