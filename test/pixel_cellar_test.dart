import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miruvor/core/models/bottle.dart';
import 'package:miruvor/core/models/cellar_grid.dart';
import 'package:miruvor/core/models/wine_type.dart';

import 'support/widget_helpers.dart';

void main() {
  test('Each 6x6 page fits 18 vertical bottles, without crossing an edge', () {
    final grid = CellarGrid();
    expect(List.generate(18, (_) => grid.take()),
        [0, 1, 2, 3, 4, 5, 12, 13, 14, 15, 16, 17, 24, 25, 26, 27, 28, 29]);
    expect(grid.take(), 36);
    expect(grid.free(30), isFalse);
    expect(grid.free(-1), isFalse);
    expect(grid.at(35), isNull);
    expect(grid.at(71), 65);
    expect(grid.at(42), isNull);
  });
  testWidgets(
      'Intake selects an existing wish, saves unit price and keeps a single wine',
      (tester) async {
    final store = await pumpApp(tester);
    try {
      final id = await store.createWine(name: 'Reserve', isWishlisted: true);
      await store.createWine(name: 'Not a wish');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('empty-13')));
      await tap(tester, find.text('위시리스트에서 선택'));
      expect(find.text('Not a wish'), findsNothing);
      await tap(tester, find.text('Reserve'));
      await enterFilter(tester, label: '수량', value: '2');
      await enterFilter(tester, label: '병당 가격 · 원', hint: '선택', value: '25000');
      await tap(tester, find.text('입고 완료'));
      final entry = (await store.entryForWine(id))!;
      expect(entry.wine.isWishlisted, isFalse);
      expect(entry.stockCount, 2);
      expect(entry.purchases.single.totalPaidKrw, 50000);
      expect(entry.bottles.map((b) => b.cellarSlot), unorderedEquals([13, 0]));
      expect(find.text('1종 · 2병'), findsOneWidget);
      expect(find.textContaining('25,000원'), findsOneWidget);
      expect(await store.database.catalogSnapshot(), hasLength(2));
    } finally {
      await disposeApp(tester, store);
    }
  });
  testWidgets(
      'A gift from the wish sheet can keep its wish and has no purchase',
      (t) async {
    final store = await pumpApp(t);
    try {
      final id = await store.createWine(name: 'Gift', isWishlisted: true);
      await t.pumpAndSettle();
      await openTab(t, '와인 찾기');
      await tap(t, find.text('Gift'));
      await tap(t, find.text('셀러에 입고'));
      await tap(t, find.byType(DropdownButtonFormField<bool>));
      await tap(t, find.text('선물').last);
      await tap(t, find.text('입고 후 위시리스트에서 빼기'));
      await tap(t, find.text('입고 완료'));
      final entry = (await store.entryForWine(id))!;
      expect(entry.wine.isWishlisted, isTrue);
      expect(entry.purchases, isEmpty);
      expect(entry.bottles.single.acquisitionKind, AcquisitionKind.gift);
      expect(find.widgetWithText(AppBar, '내 셀러'), findsOneWidget);
    } finally {
      await disposeApp(t, store);
    }
  });
  testWidgets(
      'Drag persists on both axes, rejects overlap and preserves the physical shelf',
      (t) async {
    t.view.physicalSize = const Size(360, 736);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = await pumpApp(t);
    try {
      final wine =
          await store.createWine(name: 'Riesling', type: WineType.white);
      final id = await store.receiveStock(
          wineId: wine, gift: true, quantity: 2, location: 'Fridge');
      await t.pumpAndSettle();
      final bottle = find.byKey(ValueKey('slot-$id'));
      final d = t.getSize(bottle).width + 2;
      expect(t.getSize(bottle).height, closeTo(d * 2 - 2, .01));
      expect(find.byKey(const ValueKey('empty-6')), findsNothing);
      await t.drag(bottle, Offset(d * 2, d * 2));
      await t.pumpAndSettle();
      expect((await store.findBottle(id))!.cellarSlot, 14);
      expect((await store.findBottle(id))!.storageLocation, 'Fridge');
      await t.drag(bottle, Offset(-d, -d * 2));
      await t.pumpAndSettle();
      expect((await store.findBottle(id))!.cellarSlot, 14);
      await expectLater(store.moveBottle(id, 7), throwsStateError);
      await expectLater(store.moveBottle(id, 30), throwsStateError);
      await tap(t, find.text('병 관리'));
      await tap(t, find.text('격자 이동'));
      await tap(t, find.byKey(const ValueKey('empty-35')));
      expect((await store.findBottle(id))!.cellarSlot, 29);
      await store.setBottleStatus(id, BottleStatus.consumed);
      await t.pumpAndSettle();
      expect((await store.findBottle(id))!.cellarSlot, isNull);
      expect(find.text('1종 · 1병'), findsOneWidget);
    } finally {
      await disposeApp(t, store);
    }
  });
  testWidgets(
      'Page two and type filter preserve positions while adding a nineteenth bottle',
      (t) async {
    final store = await pumpApp(t);
    try {
      final red = await store.createWine(name: 'Ruby', type: WineType.red);
      await store.receiveStock(wineId: red, gift: false, quantity: 18);
      final white = await store.createWine(name: 'Snow', type: WineType.white);
      final id =
          await store.receiveStock(wineId: white, gift: true, quantity: 1);
      await t.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      await tap(t, find.byTooltip('다음 페이지'));
      expect(find.text('Snow'), findsOneWidget);
      await tap(t, find.byTooltip('종류별 보기'));
      await tap(t, find.text('레드'));
      expect(find.text('1종 · 18병'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      await tap(t, find.byTooltip('종류별 보기'));
      await tap(t, find.text('전체'));
      expect(find.text('2종 · 19병'), findsOneWidget);
      expect((await store.findBottle(id))!.cellarSlot, 36);
    } finally {
      await disposeApp(t, store);
    }
  });
  testWidgets(
      'External and cellar notes preserve stock and record their origins',
      (t) async {
    final store = await pumpApp(t);
    try {
      final visit = await store.createWine(name: 'Visit');
      final own = await store.createWine(name: 'Mine');
      final bottle =
          await store.receiveStock(wineId: own, gift: true, quantity: 1);
      await t.pumpAndSettle();
      await tap(t, find.text('시음 기록'));
      await tap(t, find.byTooltip('4점'));
      await tap(t, find.widgetWithText(FilledButton, '저장'));
      final note = (await store.notesForWine(own)).single;
      expect(note.bottleId, bottle);
      expect(note.externalTasting, isFalse);
      expect(note.rating, 4);
      expect((await store.entryForWine(own))!.stockCount, 1);
      await openTab(t, '시음 노트');
      await tap(t, find.text('외부 시음'));
      await tap(t, find.text('Visit'));
      await enter(t, '메모', 'Floral');
      await tap(t, find.text('위시리스트에도 담기'));
      await tap(t, find.widgetWithText(FilledButton, '저장'));
      final external = (await store.notesForWine(visit)).single;
      expect(external.bottleId, isNull);
      expect(external.externalTasting, isTrue);
      expect((await store.entryForWine(visit))!.stockCount, 0);
      expect((await store.findWine(visit))!.isWishlisted, isTrue);
    } finally {
      await disposeApp(t, store);
    }
  });
  testWidgets(
      'Compact screens keep four tabs and the action buttons usable with larger text',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    t.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    t.view.viewPadding = t.view.padding;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final store = await pumpApp(t);
    try {
      final wine = await store.createWine(
          name: 'A deliberately long name for this bottle of champagne',
          type: WineType.sparkling);
      await store.receiveStock(wineId: wine, gift: true, quantity: 1);
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('종류별 보기'));
      await tap(t, find.text('스파클링').last);
      await reveal(t, find.text('시음 기록'));
      expect(find.text('병 관리').hitTestable(), findsOneWidget);
      for (final tab in ['와인 찾기', '핫딜', '시음 노트', '내 셀러']) {
        await openTab(t, tab);
        expect(t.takeException(), isNull);
      }
    } finally {
      await disposeApp(t, store);
    }
  });
}
