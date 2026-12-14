import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miruvor/core/labels/label_client.dart';
import 'package:miruvor/core/labels/label_draft.dart';
import 'package:miruvor/core/labels/label_key.dart';
import 'package:miruvor/core/models/wine_type.dart';

void main() {
  const placeholder = 'sk-local-test-placeholder';
  final path = File('assets/branding/app_icon.png').absolute.path;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await LabelKey.save(placeholder);
  });
  test('Sends only the prepared photo to OpenAI over HTTPS with Astra medium',
      () async {
    final photo = await prepareLabel(path);
    final requests = <http.Request>[];
    final client = LabelClient(
        createClient: () => MockClient((request) async {
              requests.add(request);
              return http.Response.bytes(
                  utf8.encode(jsonEncode({
                    'status': 'completed',
                    'output': [
                      {'type': 'reasoning'},
                      {
                        'type': 'message',
                        'content': [
                          {
                            'type': 'output_text',
                            'text': jsonEncode(const LabelDraft(
                                name: '샤토',
                                vintage: '2020',
                                type: WineType.red,
                                grapes: ['Merlot']))
                          }
                        ]
                      }
                    ]
                  })),
                  200);
            }));
    final draft = await client.scan(path);
    expect(draft.name, '샤토');
    expect(draft.vintage, '2020');
    expect(draft.type, WineType.red);
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.toString(), 'https://api.openai.com/v1/responses');
    expect(request.followRedirects, isFalse);
    expect(request.headers['Authorization'], 'Bearer $placeholder');
    expect(request.body, isNot(contains(placeholder)));
    final sent = jsonDecode(request.body);
    expect(sent['model'], 'gpt-6.3-astra');
    expect(sent['reasoning'], {'effort': 'medium'});
    expect(sent['store'], false);
    expect(sent['text']['format']['strict'], true);
    expect(sent['input'][0]['content'][0], {
      'type': 'input_image',
      'image_url': 'data:image/png;base64,${base64Encode(photo)}',
      'detail': 'high'
    });
  });
  test('Missing key does not start a network request', () async {
    await LabelKey.delete();
    final client = LabelClient(createClient: () => fail('Should not connect'));
    await expectLater(client.scan(path), throwsA(isA<LabelError>()));
  });
  test('HTTP errors are not retried, displayed verbatim or redirected',
      () async {
    for (final status in [301, 401, 403, 429, 503]) {
      var calls = 0;
      final client = LabelClient(
          createClient: () => MockClient((request) async {
                calls++;
                return http.Response('Error $placeholder', status,
                    headers: {'location': 'http://example.invalid'});
              }));
      await expectLater(
          client.scan(path),
          throwsA(isA<LabelError>().having(
              (e) => e.message, 'message', isNot(contains(placeholder)))));
      expect(calls, 1);
    }
  });
  test('Reject incomplete, refused or malformed model output', () async {
    for (final body in [
      {'status': 'incomplete', 'output': []},
      {
        'status': 'completed',
        'output': [
          {
            'type': 'message',
            'content': [
              {'type': 'refusal'}
            ]
          }
        ]
      },
      {
        'status': 'completed',
        'output': [
          {
            'type': 'message',
            'content': [
              {'type': 'output_text', 'text': '{}'}
            ]
          }
        ]
      },
    ]) {
      final client = LabelClient(
          createClient: () =>
              MockClient((_) async => http.Response(jsonEncode(body), 200)));
      await expectLater(client.scan(path), throwsA(isA<LabelError>()));
    }
  });
  test(
      'Missing vintage stays unknown and invalid fields never become wine data',
      () {
    final data = const LabelDraft().toJson();
    expect(LabelDraft.parse(data).vintage, isNull);
    expect(LabelDraft.parse({...data, 'vintage': 'NV'}).vintage, 'NV');
    for (final bad in [
      {'vintage': '0000'},
      {'vintage': '9999'},
      {'type': 'unknown'},
      {'id': 'injected'},
      {
        'grapes': [42]
      }
    ]) {
      expect(() => LabelDraft.parse({...data, ...bad}), throwsFormatException);
    }
  });
}
