import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miruvor/core/database/app_database.dart';
import 'package:miruvor/core/labels/dailyshot.dart';
import 'package:miruvor/core/labels/label_client.dart';
import 'package:miruvor/core/labels/label_key.dart';
import 'package:miruvor/core/media/bottle_portrait.dart';
import 'package:miruvor/core/models/price_observation.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/features/price_check/presentation/price_check_page.dart';
import 'package:miruvor/features/price_check/presentation/product_sheet.dart';

import 'support/widget_helpers.dart';

const product = 'https://dailyshot.co/m/item/123';
const photo =
    'https://d1e2y5wc27crnp.cloudfront.net/media/core/product/thumbnail/one.webp';
String fixture(
        {String url = product,
        String image = photo,
        String stock = 'InStock',
        String valid = '2035-12-01',
        String currency = 'KRW'}) =>
    '''<meta property="og:image" content="$image">
  <script type="application/ld+json">{"@type":"Product","url":"$url","category":"화이트 와인","name":"Reserve","offers":{"priceCurrency":"$currency","lowPrice":16000,"price":20000,"offerCount":"10","priceValidUntil":"$valid","availability":"https://schema.org/$stock"},"additionalProperty":[{"name":"용량","value":"750ml"}]}</script>''';

void main() {
  final url = Uri.parse(product);
  test(
      'Only canonical public item pages with the same product id can supply prices',
      () {
    expect(dailyshotUrl('$product/?tracking=1#store'), url);
    for (final value in [
      'http://dailyshot.co/m/item/1',
      'https://other.test/m/item/1',
      'https://a@dailyshot.co/m/item/1',
      'https://dailyshot.co:444/m/item/1',
      'https://dailyshot.co/m/store/1'
    ]) {
      expect(dailyshotUrl(value), isNull);
    }
    expect(() => Listing.parse(url, fixture(url: '${product}4')),
        throwsFormatException);
    final item = Listing.parse(url, fixture());
    expect(item.price, 16000);
    expect(item.displayPrice, 20000);
    expect(item.sellers, 10);
    expect(item.ml, 750);
    expect(item.image, Uri.parse(photo));
    expect(Listing.parse(url, fixture(image: 'https://other.test/p.jpg')).image,
        isNull);
    for (final page in [
      fixture(stock: 'OutOfStock'),
      fixture(valid: '2020-02-02'),
      fixture(currency: 'USD')
    ]) {
      expect(Listing.parse(url, page).price, isNull);
    }
  });
  test(
      'Search requires a matching cited URL and sends no photo or storage details',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    await LabelKey.save('sk-test-placeholder');
    String answer = product;
    final client = LabelClient(
        createClient: () => MockClient((req) async {
              final data = jsonDecode(req.body);
              expect(data['tools'].single['filters']['allowed_domains'],
                  ['dailyshot.co']);
              expect(data['model'], 'gpt-6.3-astra');
              expect(data['reasoning']['effort'], 'medium');
              expect(req.body, isNot(contains('original.jpg')));
              return http.Response(
                  jsonEncode({
                    'status': 'completed',
                    'output': [
                      {
                        'type': 'web_search_call',
                        'status': 'completed',
                        'action': {
                          'type': 'search',
                          'sources': [
                            {'url': product, 'type': 'url'}
                          ]
                        }
                      },
                      {
                        'type': 'message',
                        'content': [
                          {
                            'type': 'output_text',
                            'text': jsonEncode({'url': answer})
                          }
                        ]
                      }
                    ]
                  }),
                  200);
            }));
    const wine = Wine(id: 'w', name: 'Reserve', imagePath: 'original.jpg');
    expect(await client.product(wine), url);
    answer = '${product}4';
    expect(await client.product(wine), isNull);
  });
  test('Rejects a non-image response and never forwards auth to the image host',
      () async {
    int calls = 0;
    final shop = Dailyshot(
        createClient: () => MockClient((req) async {
              expect(req.headers.containsKey('authorization'), isFalse);
              expect(req.followRedirects, isFalse);
              calls++;
              return http.Response('<html>Error</html>', 200,
                  headers: {'content-type': 'application/octet-stream'});
            }));
    await expectLater(shop.photo(Uri.parse('https://other.test/one.jpg')),
        throwsFormatException);
    await expectLater(shop.photo(Uri.parse(photo)), throwsFormatException);
    expect(calls, 1);
  });
  test(
      'A single bottle becomes a transparent pixel portrait, wide photos are rejected',
      () {
    final src = Uint8List(100 * 100 * 4)..fillRange(0, 40000, 255);
    expect(pixelate(src, 100, 100), isNull);
    for (int y = 0; y < 100; y++) {
      final k = y < 28 ? 5 : 14;
      for (int x = 50 - k; x < 50 + k; x++) {
        src[(y * 100 + x) * 4] = 40;
      }
    }
    final pixels = pixelate(src, 100, 100)!;
    expect(pixels, hasLength(1240));
    expect(pixels[3], 0);
    expect(pixels[5 * 4 + 3], 255);
    expect(
        pixelate(Uint8List(40000)..fillRange(0, 40000, 180), 100, 100), isNull);
  });
  test(
      'Compare a fresh price with the preceding same listing and volume, suppress stale and sold out',
      () {
    const wine = Wine(id: 'w', name: 'Reserve');
    const catalog = [WineEntry(wine: wine, purchases: [], bottles: [])];
    final now = DateTime(2026, 12, 15);
    PriceObservation price(int days, int amount,
            {int? ml = 750, bool stock = true, String link = product}) =>
        PriceObservation(
            id: '$days',
            wineId: 'w',
            sourceName: 'Shop',
            url: link,
            price: amount,
            volumeMl: ml,
            observedAt: now.subtract(Duration(days: days)),
            isInStock: stock);
    final deals = Deal.rank(
        catalog,
        [
          price(6, 20000),
          price(5, 40000, ml: 1500),
          price(4, 50000, link: 'site'),
          price(0, 16000)
        ],
        now);
    expect(deals.single.drop, 20);
    expect(deals.single.previous, 20000);
    expect(
        Deal.rank(
            catalog, [price(6, 20000), price(2, 14000, stock: false)], now),
        isEmpty);
    expect(Deal.rank(catalog, [price(7, 20000)], now), isEmpty);
    expect(
        Deal.rank(catalog, [price(0, 10000), price(90, 20000)], now)
            .single
            .previous,
        isNull);
    expect(
        Deal.rank(catalog,
                [price(0, 10000, ml: null), price(4, 20000, ml: null)], now)
            .single
            .previous,
        isNull);
  });
  testWidgets(
      'Hot deals use 가격 확인, and linking requires review before adding a reference price',
      (t) async {
    final store = await pumpApp(t);
    try {
      final id = await store.createWine(name: 'Reserve', isWishlisted: true);
      await t.pumpAndSettle();
      await openTab(t, '핫딜');
      expect(find.widgetWithText(FilledButton, '가격 확인'), findsOneWidget);
      final wine = (await store.findWine(id))!;
      final sheet = checkProduct(t.element(find.byType(PriceCheckPage)), wine,
          shop: Dailyshot(
              createClient: () => MockClient((req) async {
                    expect(req.url, url);
                    expect(req.headers.containsKey('authorization'), isFalse);
                    return http.Response.bytes(
                        utf8.encode(fixture(image: '')), 200,
                        headers: {'content-type': 'text/html; charset=utf-8'});
                  })));
      await t.pumpAndSettle();
      await enterFilter(t,
          label: '데일리샷 상품 주소',
          hint: 'https://dailyshot.co/m/item/…',
          value: product);
      await tap(t, find.text('주소로 확인'));
      expect(find.text('최저 16,000원'), findsOneWidget);
      expect((await store.findWine(id))!.portraitSource, isNull);
      await tap(t, find.text('같은 상품으로 연결'));
      await sheet;
      expect((await store.findWine(id))!.portraitSource, product);
      expect(find.text('16,000원'), findsOneWidget);
      await tap(t, find.widgetWithText(FilledButton, '가격 확인'));
      expect(
          find.descendant(
              of: find.byType(BottomSheet),
              matching: find.textContaining('데일리샷 ·')),
          findsOneWidget);
      await store.clearProduct(id);
      expect((await store.findWine(id))!.portraitSource, isNull);
      expect(
          (await store.database
                  .select(store.database.priceObservationRecords)
                  .getSingle())
              .price,
          16000);
    } finally {
      await disposeApp(t, store);
    }
  });
}
