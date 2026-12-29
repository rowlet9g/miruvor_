import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/core/models/wine_type.dart';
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
import 'package:miruvor/core/store/miruvor_store.dart';
import 'package:miruvor/features/cellar/presentation/add_wine_page.dart';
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
  testWidgets(
      'Initial bottles differ for the two white wines even before a product is linked',
      (t) async {
    Future<Uint8List> render(String name, String id) async {
      await t.pumpWidget(Center(
          child: PixelBottle(
              wine: Wine(id: id, name: name, type: WineType.white))));
      final painter = t.widget<CustomPaint>(find.byType(CustomPaint)).painter!;
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(10, 31));
      final picture = recorder.endRecording();
      final result = await t.runAsync(() async {
        final image = await picture.toImage(10, 31);
        final data = await image.toByteData();
        image.dispose();
        return Uint8List.sublistView(data!);
      });
      picture.dispose();
      return result!;
    }

    final first = await render('Festiu', '1');
    expect(await render('Uneori Moscato', '2'), isNot(orderedEquals(first)));
    expect(await render('Festiu', '3'), orderedEquals(first));
  });

  test('Short product numbers are allowed only in the user input field', () {
    expect(dailyshotInput(' 9576 '), Uri.https('dailyshot.co', '/m/item/9576'));
    expect(dailyshotInput('$product?item=456#shop'), url);
    expect(dailyshotUrl('9576'), isNull);
    for (final v in [
      '0',
      '000123',
      '-1',
      '123?item=1',
      '1 2',
      '1234567890123',
      'http://dailyshot.co/m/item/123',
      'https://other.test/m/item/123'
    ]) {
      expect(dailyshotInput(v), isNull);
    }
    expect(
        () => Listing.parse(url, fixture(url: '123')), throwsFormatException);
  });

  test(
      'Public search normalizes accents, drops seller ids and deduplicates only allowed product links',
      () async {
    expect(shopQuery(' BARO\u0301N   DE VALLS '), 'baron de valls');
    expect(shopQuery('바론 데 발스 레드'), '바론 데 발스 레드');
    final shop = Dailyshot(
        createClient: () => MockClient((request) async {
              expect(
                  request.url,
                  Uri.https('dailyshot.co', '/m/search/result',
                      {'q': 'baron de valls'}));
              expect(request.headers.containsKey('authorization'), false);
              expect(request.followRedirects, false);
              return http.Response.bytes(utf8.encode('''
      <a href="/m/item/9576?item=1234"><img alt="레드"></a>
      <a href="/m/item/9576?item=5678"><img alt="레드"></a>
      <a href="https://dailyshot.co/m/item/9575"><img alt="화이트"></a>
      <a href="//other.test/m/item/234"><img alt="다른 사이트"></a>
      <a href="/m/store/347"><img alt="매장"></a>'''), 200,
                  headers: {'content-type': 'text/html'});
            }));
    expect(await shop.search('BARÓN DE VALLS'), [
      (name: '레드', url: dailyshotInput('9576')!),
      (name: '화이트', url: dailyshotInput('9575')!),
    ]);
  });

  test('Close-up artwork preserves colour and the position of ink on the label',
      () {
    final img = Uint8List(100 * 100 * 4)..fillRange(0, 40000, 255);
    for (int y = 0; y < 100; y++) {
      for (int x = 0; x < 100; x++) {
        img[(y * 100 + x) * 4 + (x < 50 ? 0 : 1)] = 16;
      }
    }
    expect(pixelate(img, 100, 100), isNull);
    final swatches = labelSwatches(img, 100, 100);
    expect(swatches, hasLength(72));
    expect(swatches.first >> 16 & 255, lessThan(60));
    expect(swatches.last >> 16 & 255, greaterThan(200));
    expect(swatches.last >> 8 & 255, lessThan(60));
  });

  test(
      'Wine creation, portrait and optional price are atomic. Unlink preserves the photo',
      () async {
    final store = MiruvorStore(database: AppDatabase.inMemory());
    try {
      WineProduct selection(int n) => (
            name: 'Example',
            source: product,
            pixels: Uint8List(n),
            price: 12000,
            volumeMl: 750
          );
      await expectLater(store.createWine(name: 'Bad', product: selection(1)),
          throwsArgumentError);
      expect(await store.database.catalogSnapshot(), isEmpty);
      final id = await store.createWine(
          name: 'Wine', imagePath: 'local.png', product: selection(1240));
      final wine = (await store.findWine(id))!;
      expect(wine.portrait, hasLength(1240));
      expect(wine.portraitSource, product);
      expect((await store.latestPriceForWine(id))!.price, 12000);
      await store.clearProduct(id);
      expect((await store.findWine(id))!.imagePath, 'local.png');
      expect((await store.findWine(id))!.portrait, isNull);
      expect((await store.latestPriceForWine(id))!.price, 12000);
    } finally {
      await store.close();
    }
  });

  testWidgets(
      'Select a Dailyshot result during registration without writing any data until save',
      (t) async {
    final store = await pumpApp(t);
    try {
      final shop = Dailyshot(
          createClient: () => MockClient((req) async {
                final search = req.url.path == '/m/search/result';
                if (!search) expect(req.url, url);
                return http.Response.bytes(
                    utf8.encode(search
                        ? '<a href="/m/item/123?item=9"><img alt="레드"></a>'
                        : fixture(image: '')),
                    200,
                    headers: {'content-type': 'text/html'});
              }));
      String? saved;
      final context = t.element(find.byType(Scaffold).first);
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  AddWinePage(shop: shop, onCreated: (id) => saved = id)));
      await t.pumpAndSettle();
      await enter(t, '이름', 'BARÓN DE VALLS');
      await tap(t, find.text('데일리샷에서 병 찾기'));
      await tap(t, find.text('와인 이름으로 검색'));
      await tap(t, find.text('상품 번호 123'));
      await tap(t, find.text('최저가를 참고 가격으로 저장'));
      await tap(t, find.text('이 상품 선택'));
      expect(await store.database.catalogSnapshot(), isEmpty);
      await tap(t, find.widgetWithText(FilledButton, '저장'));
      final wine = (await store.findWine(saved!))!;
      expect(wine.name, 'BARÓN DE VALLS');
      expect(wine.portraitSource, product);
      expect(await store.latestPriceForWine(saved!), isNull);
    } finally {
      await disposeApp(t, store);
    }
  });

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
          label: '데일리샷 상품 번호 또는 주소',
          hint: '예: 9576 · 전체 링크 붙여넣기 가능',
          value: '123');
      await tap(t, find.text('상품 확인'));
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
