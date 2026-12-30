import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miruvor/core/database/app_database.dart';
import 'package:miruvor/core/media/producer_images.dart';
import 'package:miruvor/core/media/bottle_portrait.dart';
import 'package:miruvor/core/store/miruvor_store.dart';
import 'package:miruvor/features/cellar/presentation/portrait_picker.dart';

class _Photos implements ProducerImages {
  bool closed = false;
  @override
  void close() {
    closed = true;
  }

  @override
  Stream<PortraitOption> find(String input) async* {
    final image = File('assets/branding/app_icon.png').readAsBytesSync();
    for (final id in [12, 31]) {
      yield (
        image: image,
        pixels: Uint8List(1240)..[0] = id,
        host: 'photo$id.example'
      );
    }
  }
}

void main() {
  test('A white neck remains outlined and the red cap survives reduction', () {
    final src = Uint8List(100 * 160 * 4)..fillRange(0, 100 * 160 * 4, 255);
    for (int y = 0; y < 160; y++) {
      for (int x = 30; x < 70; x++) {
        final i = (y * 100 + x) * 4;
        if (y < 5 && x >= 42 && x < 58) {
          src[i + 1] = src[i + 2] = 0;
        } else if (y >= 50) {
          src[i + 2] = 125;
        }
      }
    }
    final art = pixelate(src, 100, 160)!;
    const cap = 4 * (10 + 4);
    expect(art[cap] - art[cap + 1], greaterThan(130));
    for (int y = 1; y < 9; y++) {
      final line = art.sublist(y * 40, y * 40 + 40);
      expect([for (int i = 3; i < 40; i += 4) line[i]].where((a) => a == 255),
          hasLength(4));
    }
  });
  test(
      'Extract product gallery, structured data and lazy images without ads, duplicate links or invalid destinations',
      () {
    final page = Uri.parse('https://producer.example/products/item/');
    expect(
        pictureLinks(page, '''
    <meta property="og:image" content="/bottle.jpg">
    <script type="application/ld+json">{"@graph":[{"@type":"Product","image":[{"url":"//cdn.example/white.png"},"/bottle.jpg#preview"]}]}</script>
    <script type="application/ld+json">oops</script>
    <header><img src="/other.jpg"></header><img src="/logo.png">
    <img src="/small.png" data-large_image="large.webp">
    <img data-src="../rose.jpg">
    <img src="http://other.example/item.jpg">
    <img src="https://127.0.0.1/item.jpg">
    <img src="data:image/png,broken">
    <section class="related"><img src="other.jpg"></section>'''),
        [
          'https://producer.example/bottle.jpg',
          'https://cdn.example/white.png',
          'https://producer.example/products/item/large.webp',
          'https://producer.example/products/rose.jpg'
        ].map(Uri.parse));
  });

  test('Reject unsupported input before contacting a host', () async {
    for (final raw in [
      '',
      'not a link',
      'file:///picture.jpg',
      'http://winery.example',
      'https://localhost/',
      'https://user@winery.example/',
      'https://winery.example:8080/',
      'https://127.0.0.1/'
    ]) {
      await expectLater(
          ProducerImages().find(raw).toList(), throwsFormatException);
    }
    for (final raw in [
      '0.0.0.0',
      '127.0.0.1',
      '192.168.1.1',
      '169.254.1.1',
      '10.0.0.1',
      '172.16.0.1',
      '::1',
      'fe80::abcd',
      '::ffff:127.0.0.1',
      'fc00::1'
    ]) {
      expect(publicImageAddress(InternetAddress(raw)), isFalse);
    }
  });

  test('Manually selected artwork survives price changes and unlinking',
      () async {
    final store = MiruvorStore(database: AppDatabase.inMemory());
    try {
      final ink = Uint8List(1240)..[0] = 42;
      final id = await store.createWine(name: 'Moscato', customPortrait: ink);
      await store.saveProduct(id, (
        name: 'Moscato',
        source: 'https://dailyshot.co/m/item/123',
        pixels: Uint8List(1240),
        price: 12345,
        volumeMl: 750
      ));
      expect((await store.findWine(id))!.displayPortrait, orderedEquals(ink));
      await store.clearProduct(id);
      expect((await store.findWine(id))!.displayPortrait, orderedEquals(ink));
      expect((await store.latestPriceForWine(id))!.price, 12345);
      await expectLater(store.applySelection(id, customPortrait: Uint8List(1)),
          throwsArgumentError);
      expect((await store.findWine(id))!.displayPortrait, orderedEquals(ink));
    } finally {
      await store.close();
    }
  });

  testWidgets(
      'Picker returns the second explicit selection and discards stale candidates',
      (t) async {
    Uint8List? selected;
    final sources = <_Photos>[];
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    onPressed: () async {
                      selected = await showModalBottomSheet<Uint8List>(
                          context: ctx,
                          isScrollControlled: true,
                          builder: (_) => PortraitPicker(create: () {
                                final source = _Photos();
                                sources.add(source);
                                return source;
                              }));
                    },
                    child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'https://producer.example/wine');
    await t.tap(find.text('사진 찾기'));
    await t.pumpAndSettle();
    expect(find.text('선택'), findsNWidgets(2));
    expect(selected, isNull);
    await t.enterText(
        find.byType(TextField), 'https://producer.example/second');
    await t.pumpAndSettle();
    expect(find.text('선택'), findsNothing);
    await t.tap(find.text('사진 찾기'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('선택').last);
    await t.tap(find.text('선택').last);
    await t.pumpAndSettle();
    expect(selected!.first, 31);
    expect(sources.every((e) => e.closed), isTrue);
  });
}
