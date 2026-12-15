import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:miruvor/core/database/app_database.dart';
import 'package:miruvor/core/labels/label_client.dart';
import 'package:miruvor/core/labels/label_draft.dart';
import 'package:miruvor/core/labels/label_key.dart';
import 'package:miruvor/core/labels/wine_lookup.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/models/wine_type.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/core/store/miruvor_store.dart';
import 'package:miruvor/features/cellar/presentation/add_wine_page.dart';
import 'package:miruvor/features/shared/presentation/photo_picker_field.dart';

import 'support/widget_helpers.dart';

class _Scanner extends LabelClient {
  int calls = 0;
  final result = Completer<LabelDraft>();
  final queries = <WineLookup>[];
  final web = Completer<WineFacts>();
  @override
  Future<WineFacts> lookup(WineLookup query) {
    queries.add(query);
    return web.future;
  }

  @override
  Future<LabelDraft> scan(String path) {
    calls++;
    return result.future;
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  late _Scanner scanner;
  late MiruvorStore store;
  late String id;
  Future<void> start(WidgetTester tester, {String name = '내 이름'}) async {
    scanner = _Scanner();
    store = MiruvorStore(database: AppDatabase.inMemory());
    id = await store.createWine(
        name: name, imagePath: 'photo.jpg', isWishlisted: true);
    final wine = await store.findWine(id);
    await tester.pumpWidget(MiruvorScope(
        store: store,
        child: MaterialApp(
            home: AddWinePage(initialWine: wine, labelClient: scanner))));
    await tester.pumpAndSettle();
    await tap(tester, find.text('AI로 라벨 읽기'));
  }

  Future<void> confirm(WidgetTester tester) async {
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)),
        '  sk-test-local-placeholder  ');
    await tester.pump();
    await tester.tap(find.text('키 저장 후 인식'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }

  testWidgets('Consent is required, selection and edits stay local until Save',
      (tester) async {
    await start(tester);
    await tap(tester, find.text('취소'));
    expect(scanner.calls, 0);
    expect(await LabelKey.exists(), isFalse);
    await tap(tester, find.text('AI로 라벨 읽기'));
    await confirm(tester);
    scanner.result.complete(const LabelDraft(
        name: 'AI 이름',
        producer: 'Domaine',
        type: WineType.red,
        vintage: '2021',
        grapes: ['Pinot Noir']));
    await tester.pumpAndSettle();
    expect(scanner.calls, 1);
    expect(scanner.queries, isEmpty);
    expect(await LabelKey.read(), 'sk-test-local-placeholder');
    expect(find.text('선택한 4개 적용'), findsOneWidget);
    await tap(tester, find.text('선택한 4개 적용'));
    expect((await store.findWine(id))!.producer, isNull);
    await enter(tester, '생산자', 'Domaine corrigé');
    await tap(tester, find.text('수정 저장'));
    final saved = (await store.findWine(id))!;
    expect(saved.name, '내 이름');
    expect(saved.producer, 'Domaine corrigé');
    expect(saved.vintageKind, VintageKind.year);
    expect(saved.vintage, 2021);
    expect(saved.type, WineType.red);
    expect(saved.grapeVarieties, ['Pinot Noir']);
    expect(saved.isWishlisted, isTrue);
    expect(saved.imagePath, 'photo.jpg');
    await disposeApp(tester, store);
  });

  final facts = WineFacts(const LabelDraft(country: 'Germany'), {
    'country': Uri.parse('https://example.org/wine'),
  });

  testWidgets(
      'Label and sourced suggestions can be reviewed together before saving',
      (tester) async {
    await start(tester, name: 'HENKELL TROCKEN');
    await confirm(tester);
    scanner.result.complete(const LabelDraft(
        name: 'HENKELL TROCKEN',
        producer: 'HENKELL',
        type: WineType.sparkling));
    scanner.web.complete(facts);
    await tester.pumpAndSettle();
    expect(scanner.queries.single.missing, {'country', 'region', 'grapes'});
    expect(find.text('국가 · 웹 검색'), findsOneWidget);
    expect(find.text('출처 · example.org'), findsOneWidget);
    await tap(tester, find.text('선택한 3개 적용'));
    expect((await store.findWine(id))!.country, isNull);
    await tap(tester, find.text('수정 저장'));
    final wine = (await store.findWine(id))!;
    expect(wine.country, 'Germany');
    expect(wine.region, isNull);
    expect(wine.producer, 'HENKELL');
    expect(wine.vintageKind, VintageKind.unknown);
    await disposeApp(tester, store);
  });

  testWidgets('User can opt out of paid search', (tester) async {
    await start(tester);
    await tap(tester, find.text('빈칸은 웹에서 검색'));
    await confirm(tester);
    scanner.result
        .complete(const LabelDraft(name: '내 이름', producer: 'Domaine'));
    await tester.pumpAndSettle();
    expect(scanner.queries, isEmpty);
    await tap(tester, find.text('선택한 1개 적용'));
    await disposeApp(tester, store);
  });

  testWidgets(
      'Failed lookup preserves label fields and offers no changes to existing country',
      (tester) async {
    await start(tester);
    await confirm(tester);
    scanner.result.complete(const LabelDraft(name: '내 이름', country: 'Chile'));
    await tester.pump();
    expect(scanner.queries.single.missing, {'region', 'grapes'});
    scanner.web.completeError(const LabelError('검색 연결 실패'));
    await tester.pumpAndSettle();
    expect(find.textContaining('검색 연결 실패'), findsOneWidget);
    await tap(tester, find.text('선택한 1개 적용'));
    expect(find.text('Chile'), findsOneWidget);
    await disposeApp(tester, store);
  });

  testWidgets('Search saved wine without photo upload or changing typed region',
      (tester) async {
    await LabelKey.save('sk-saved-local-placeholder');
    await start(tester, name: 'HENKELL TROCKEN');
    await tap(tester, find.text('취소'));
    await enter(tester, '지역', 'My region');
    await tap(tester, find.text('국가·지역·품종 빈칸 검색'));
    scanner.web.complete(facts);
    await tap(tester, find.text('웹 검색'));
    expect(scanner.calls, 0);
    expect(scanner.queries.single.missing, {'country', 'grapes'});
    expect(find.text('웹 검색 결과'), findsOneWidget);
    await tap(tester, find.text('선택한 1개 적용'));
    await tap(tester, find.text('수정 저장'));
    final saved = (await store.findWine(id))!;
    expect(saved.region, 'My region');
    expect(saved.country, 'Germany');
    await disposeApp(tester, store);
  });

  testWidgets('Changing a wine during lookup discards stale suggestions',
      (tester) async {
    await LabelKey.save('sk-saved-local-placeholder');
    await start(tester, name: 'HENKELL TROCKEN');
    await tap(tester, find.text('취소'));
    await tap(tester, find.text('국가·지역·품종 빈칸 검색'));
    await tester.tap(find.text('웹 검색'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(scanner.queries, hasLength(1));
    await tester.enterText(
        find.widgetWithText(TextFormField, '이름'), 'Another wine');
    scanner.web.complete(facts);
    await tester.pumpAndSettle();
    expect(find.text('웹 검색 결과'), findsNothing);
    expect(find.textContaining('검색 중 입력이 바뀌어'), findsOneWidget);
    await tap(tester, find.text('수정 저장'));
    final saved = (await store.findWine(id))!;
    expect(saved.name, 'Another wine');
    expect(saved.country, isNull);
    await disposeApp(tester, store);
  });

  testWidgets('Replacing the photo discards a late draft', (tester) async {
    await start(tester);
    await confirm(tester);
    expect(scanner.calls, 1);
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pump();
    tester
        .widget<PhotoPickerField>(find.byType(PhotoPickerField))
        .onImageSelected('other.jpg');
    scanner.result.complete(const LabelDraft(vintage: 'NV'));
    await tester.pumpAndSettle();
    expect(find.text('라벨 인식 결과'), findsNothing);
    expect(find.text('내 이름'), findsOneWidget);
    await disposeApp(tester, store);
  });

  testWidgets('Failed recognition keeps manual inputs and saving available',
      (tester) async {
    await start(tester);
    await confirm(tester);
    scanner.result.completeError(const LabelError('연결 실패'));
    await tester.pumpAndSettle();
    expect(find.text('연결 실패'), findsOneWidget);
    await enter(tester, '지역', 'Bourgogne');
    await tap(tester, find.text('수정 저장'));
    final saved = (await store.findWine(id))!;
    expect(saved.name, '내 이름');
    expect(saved.region, 'Bourgogne');
    expect(saved.vintageKind, VintageKind.unknown);
    await disposeApp(tester, store);
  });

  testWidgets(
      'Saved key is reusable without displaying it or sending on cancel',
      (tester) async {
    await LabelKey.save('sk-saved-local-placeholder');
    await start(tester);
    expect(find.text('보내고 인식'), findsOneWidget);
    expect(find.textContaining('sk-saved'), findsNothing);
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        findsNothing);
    await tap(tester, find.text('취소'));
    expect(scanner.calls, 0);
    expect(await LabelKey.read(), 'sk-saved-local-placeholder');
    await disposeApp(tester, store);
  });

  testWidgets(
      'Home settings rejects an ID and supports key rotation and removal',
      (tester) async {
    final appStore = await pumpApp(tester);
    await tap(tester, find.byTooltip('설정'));
    await tap(tester, find.text('AI 라벨 설정'));
    final input = find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(TextField));
    expect(tester.widget<TextField>(input).obscureText, isTrue);
    await tester.enterText(input, 'proj_123456');
    await tap(tester, find.text('키 저장'));
    expect(await LabelKey.exists(), false);
    await tester.enterText(input, 'sk-first-placeholder');
    await tap(tester, find.text('키 저장'));
    expect(await LabelKey.read(), 'sk-first-placeholder');
    await tap(tester, find.byTooltip('설정'));
    await tap(tester, find.text('AI 라벨 설정'));
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    await tester.enterText(input, 'sk-replacement-placeholder');
    await tap(tester, find.text('변경 저장'));
    expect(await LabelKey.read(), 'sk-replacement-placeholder');
    await tap(tester, find.byTooltip('설정'));
    await tap(tester, find.text('AI 라벨 설정'));
    await tap(tester, find.text('기기에서 키 삭제'));
    expect(await LabelKey.exists(), true);
    await tap(tester, find.text('삭제'));
    expect(await LabelKey.exists(), false);
    await disposeApp(tester, appStore);
  });
}
