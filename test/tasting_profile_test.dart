import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miruvor/core/models/tasting_note.dart';
import 'package:miruvor/features/tasting_notes/presentation/tasting_profile.dart';

import 'support/widget_helpers.dart';

void main() {
  Finder dot(String id) => find.byKey(ValueKey(id));
  testWidgets(
      'A single optional scale is enough. Toggling the last score off rejects an empty edit',
      (t) async {
    final store = await pumpApp(t);
    try {
      final wine = await store.createWine(name: 'Blanc');
      final bottle =
          await store.receiveStock(wineId: wine, gift: true, quantity: 1);
      await t.pumpAndSettle();
      await tap(t, find.text('시음 기록'));
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.text('사진 첨부'), findsOneWidget);
      await tap(t, dot('sweetness-4'));
      await tap(t, dot('sweetness-4'));
      await tap(t, dot('acidity-1'));
      await tap(t, find.text('저장'));
      final n = (await store.notesForWine(wine)).single;
      expect([n.acidity, n.sweetness, n.body, n.tannin], [1, null, null, null]);
      expect(n.bottleId, bottle);
      expect(n.rating, isNull);
      expect(n.memo, isNull);
      expect((await store.entryForWine(wine))!.stockCount, 1);
      await openTab(t, '시음 노트');
      expect(find.bySemanticsLabel(RegExp('산도 1단계')), findsOneWidget);
      expect(find.text('당도'), findsNothing);
      await tap(t, find.text('Blanc'));
      await tap(t, dot('acidity-1'));
      await tap(t, find.text('수정 저장'));
      expect(find.textContaining('하나 이상'), findsOneWidget);
      expect((await store.findTastingNote(n.id))!.acidity, 1);
    } finally {
      await disposeApp(t, store);
    }
  });

  testWidgets(
      'Change, clear and keep independent dots while preserving legacy tasting fields and photo',
      (t) async {
    final store = await pumpApp(t);
    try {
      final id = await store.createWine(name: 'Reserve');
      const path = 'assets/branding/app_icon.png';
      final note = await store.addTastingNote(
          wineId: id,
          externalTasting: true,
          memo: 'Original notes',
          imagePath: path,
          buyAgain: BuyAgain.yes,
          acidity: 2,
          sweetness: 4,
          body: 3,
          tannin: 5,
          rating: 3.5);
      await t.pumpAndSettle();
      await openTab(t, '시음 노트');
      await tap(t, find.text('Reserve'));
      expect(find.text('Original notes'), findsOneWidget);
      expect(find.text('사진 첨부'), findsNothing);
      await tap(t, dot('acidity-5'));
      await tap(t, dot('sweetness-4'));
      await tap(t, dot('tannin-1'));
      await tap(t, find.text('수정 저장'));
      final n = (await store.findTastingNote(note))!;
      expect([n.acidity, n.sweetness, n.body, n.tannin], [5, null, 3, 1]);
      expect(n.externalTasting, isTrue);
      expect(n.imagePath, path);
      expect(n.buyAgain, BuyAgain.yes);
      expect(n.rating, 3.5);
      expect(n.memo, 'Original notes');
      expect(find.text('총평'), findsOneWidget);
      expect(find.text('당도'), findsNothing);
    } finally {
      await disposeApp(t, store);
    }
  });

  testWidgets(
      'Both journal and detail indent manual and soft wraps inside the value column',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 660);
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final store = await pumpApp(t);
    try {
      final id = await store.createWine(name: 'Citrus');
      const taste = 'Fresh\nLight and crisp, with a mineral finish.';
      await store.addTastingNote(
          wineId: id,
          aroma: 'Apple',
          palate: taste,
          pairing: 'Sushi',
          sweetness: 2,
          body: 4);
      await t.pumpAndSettle();
      await openTab(t, '시음 노트');
      for (final detail in [false, true]) {
        if (detail) await openDetail(t, 'Citrus');
        await reveal(t, find.text(taste));
        final x = t.getTopLeft(find.text(taste)).dx;
        expect(t.getTopLeft(find.text('맛')).dx, lessThan(x));
        expect(t.getTopLeft(find.text('Apple')).dx, x);
        expect(t.getTopLeft(find.text('Sushi')).dx, x);
        final paragraph = t.renderObject<RenderParagraph>(find.text(taste));
        final boxes = paragraph.getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: taste.length));
        expect(boxes.length, greaterThanOrEqualTo(3));
        expect(boxes.where((b) => b.right > b.left).map((b) => b.left),
            everyElement(closeTo(boxes.first.left, 0.01)));
        expect(find.byType(TastingProfile), findsOneWidget);
        expect(find.text('산도'), findsNothing);
        expect(find.text('총평'), findsNothing);
        expect(t.takeException(), isNull);
      }
    } finally {
      await disposeApp(t, store);
    }
  });

  testWidgets(
      'Compact editor grows with text, keeps newlines and saves all four attributes',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 660);
    t.view.viewPadding = const FakeViewPadding(bottom: 48);
    t.view.padding = t.view.viewPadding;
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final store = await pumpApp(t);
    try {
      final id = await store.createWine(name: 'Chateau Rouge');
      await t.pumpAndSettle();
      await openDetail(t, 'Chateau Rouge');
      await tap(t, find.text('시음 추가'));
      final field = find.widgetWithText(TextFormField, '맛');
      final height = t.getSize(field).height;
      const taste = 'Line A\nLine B\nLine C\nLine D';
      await enter(t, '맛', taste);
      expect(t.getSize(field).height, greaterThan(height));
      for (final name in ['acidity-2', 'sweetness-1', 'body-5', 'tannin-4']) {
        await tap(t, dot(name));
      }
      await tap(t, find.widgetWithText(FilledButton, '저장'));
      final n = (await store.notesForWine(id)).single;
      expect(n.palate, taste);
      expect([n.acidity, n.sweetness, n.body, n.tannin], [2, 1, 5, 4]);
    } finally {
      await disposeApp(t, store);
    }
  });
}
