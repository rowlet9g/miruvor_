import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miruvor/core/labels/label_client.dart';
import 'package:miruvor/core/labels/label_draft.dart';
import 'package:miruvor/core/labels/label_key.dart';
import 'package:miruvor/core/labels/wine_lookup.dart';
import 'package:miruvor/core/models/wine_type.dart';

const query = WineLookup(
    LabelDraft(
        name: 'HENKELL TROCKEN', producer: 'HENKELL', type: WineType.sparkling),
    {'country', 'region', 'grapes'});
const page = 'https://example.org/wine';
const citation = 'https://example.com/product';
List<dynamic> output(Map<String, dynamic> values) => [
      {
        'type': 'web_search_call',
        'status': 'completed',
        'action': {
          'type': 'search',
          'sources': [
            {'type': 'url', 'url': page}
          ]
        }
      },
      {
        'type': 'message',
        'content': [
          {
            'type': 'output_text',
            'text': '${jsonEncode(values)}\n[1]($citation)',
            'annotations': [
              {'type': 'url_citation', 'url': citation}
            ]
          }
        ]
      }
    ];

void main() {
  test('Name and style only, real web tool required, separately cited fields',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    await LabelKey.save('sk-fake-key-placeholder');
    final requests = <http.Request>[];
    final client = LabelClient(
        createClient: () => MockClient((request) async {
              requests.add(request);
              return http.Response(
                  jsonEncode({
                    'status': 'completed',
                    'output': output({
                      'country': {'value': 'Germany', 'url': page},
                      'grapes': {
                        'value': ['Chardonnay'],
                        'url': citation
                      },
                      'vintage': {'value': '2021', 'url': page}
                    })
                  }),
                  200);
            }));
    final facts = await client.lookup(query);
    final req = requests.single;
    final sent = jsonDecode(req.body);
    expect(req.url.toString(), 'https://api.openai.com/v1/responses');
    expect(req.followRedirects, isFalse);
    expect(sent['model'], 'gpt-6.3-astra');
    expect(sent['reasoning'], {'effort': 'medium'});
    expect(sent['store'], isFalse);
    expect(sent['tools'], [
      {'type': 'web_search'}
    ]);
    expect(sent['tool_choice'], 'required');
    expect(sent['include'], ['web_search_call.action.sources']);
    expect(sent['max_tool_calls'], 2);
    expect(jsonDecode(sent['input']), {
      'name': 'HENKELL TROCKEN',
      'producer': 'HENKELL',
      'type': 'sparkling',
      'missing': ['country', 'region', 'grapes']
    });
    expect(req.body, isNot(contains('input_image')));
    expect(req.body, isNot(contains('sk-fake')));
    expect(facts.values.country, 'Germany');
    expect(facts.values.grapes, ['Chardonnay']);
    expect(facts.sources,
        {'country': Uri.parse(page), 'grapes': Uri.parse(citation)});
    expect(facts.values.vintage, isNull);
    expect(facts.values.region, isNull);
  });

  test('Reject unsourced and non-web links, unrequested or malformed fields',
      () {
    const regionOnly =
        WineLookup(LabelDraft(name: 'Cuvee', country: 'France'), {'region'});
    for (final url in [
      'https://example.org/other',
      'http://example.org/',
      'javascript:alert(1)',
      'https://a@b.example/'
    ]) {
      final raw = output({
        'country': {'value': 'Other', 'url': page},
        'region': {'value': 'Bourgogne', 'url': url},
      });
      raw.first['action']['sources'].add({
        'type': 'url',
        'url': url == 'https://example.org/other' ? page : url
      });
      expect(regionOnly.parse(raw).sources, isEmpty);
    }
    final facts = query.parse(output({
      'country': {'value': 'France', 'url': page},
      'region': {'value': 'invalid\nregion', 'url': page},
      'grapes': {
        'value': [42],
        'url': citation
      },
    }));
    expect(facts.sources.keys, ['country']);
    expect(query.parse(output({})).sources, isEmpty);
    expect(() => query.parse(output({})..removeAt(0)), throwsFormatException);
  });

  test('Missing identity or no requested fields never sends a web request',
      () async {
    final client =
        LabelClient(createClient: () => fail('Unexpected network request'));
    for (final lookup in const [
      WineLookup(LabelDraft(producer: 'Henkell'), {'country'}),
      WineLookup(LabelDraft(name: 'Cuvee'), {}),
    ]) {
      await expectLater(client.lookup(lookup), throwsA(isA<LabelError>()));
    }
  });
}
