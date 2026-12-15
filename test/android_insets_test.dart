import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/widget_helpers.dart';

void main() {
  const height = 748.0;
  const navHeight = 48.0;

  void setScreen(WidgetTester tester) {
    final view = tester.view;
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(360, height);
    view.viewPadding = const FakeViewPadding(top: 24, bottom: navHeight);
    view.padding = view.viewPadding;
    addTearDown(() {
      view.resetViewInsets();
      view.resetPadding();
      view.resetViewPadding();
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });
  }

  testWidgets('Wine registration keeps Save above the keyboard and system bar',
      (tester) async {
    setScreen(tester);
    final store = await pumpApp(tester);
    try {
      await openTab(tester, '와인 찾기');
      await tap(tester, find.text('이름으로 찾기'));
      await enter(tester, '이름', 'Reserva');
      final save = find.widgetWithText(FilledButton, '저장');
      for (final keyboard in [0.0, 300.0, 0.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        tester.view.padding =
            FakeViewPadding(top: 24, bottom: keyboard > 0 ? 0 : navHeight);
        await tester.pumpAndSettle();
        await reveal(tester, save);
        final boundary = height - (keyboard > 0 ? keyboard : navHeight);
        expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(boundary));
        expect(save.hitTestable(), findsOneWidget);
      }
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
          (await store.database.catalogSnapshot()).single.wine.name, 'Reserva');
    } finally {
      await disposeApp(tester, store);
    }
  });

  testWidgets('Wine detail and price sheet stay clear of Android navigation',
      (tester) async {
    setScreen(tester);
    final store = await pumpApp(tester);
    try {
      await store.createWine(name: 'Gran Reserva Cabernet Sauvignon 2021');
      await tester.pumpAndSettle();
      await openDetail(tester, 'Gran Reserva');
      final lastNote = find.text('아직 작성된 테이스팅 노트가 없습니다.');
      await reveal(tester, lastNote);
      expect(tester.getBottomLeft(lastNote).dy,
          lessThanOrEqualTo(height - navHeight));
      await tap(tester, find.text('가격 추가'));
      final save = find.widgetWithText(FilledButton, '저장');
      expect(
          tester.getBottomLeft(save).dy, lessThanOrEqualTo(height - navHeight));
      expect(save.hitTestable(), findsOneWidget);
    } finally {
      await disposeApp(tester, store);
    }
  });

  testWidgets('Bottom tabs adjust once when switching to gesture navigation',
      (tester) async {
    setScreen(tester);
    final store = await pumpApp(tester);
    try {
      final tab = find.descendant(
          of: find.byType(NavigationBar), matching: find.text('내 셀러'));
      final original = tester.getBottomLeft(tab).dy;
      expect(original, lessThanOrEqualTo(height - navHeight));
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 20);
      tester.view.padding = tester.view.viewPadding;
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(tab).dy, original + navHeight - 20);
      await tap(tester, tab);
      expect(find.text('0종 · 0병'), findsOneWidget);
    } finally {
      await disposeApp(tester, store);
    }
  });
}
