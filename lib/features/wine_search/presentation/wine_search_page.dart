import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/features/cellar/presentation/wine_flow.dart';
import 'package:miruvor/features/cellar/presentation/cellar_page.dart';
import 'package:miruvor/features/cellar/presentation/wine_detail_page.dart';
import 'package:miruvor/features/price_check/presentation/product_sheet.dart';
import 'package:miruvor/features/shared/presentation/wine_row.dart';
import 'package:miruvor/features/tasting_notes/presentation/tasting_notes_page.dart';

class WineSearchPage extends StatelessWidget {
  const WineSearchPage({required this.onStock, super.key});
  final ValueChanged<String> onStock;
  Future<void> _find(BuildContext context, [ImageSource? src]) async {
    final wine = await registerWine(context, src);
    if (wine != null && context.mounted) await _info(context, wine);
  }

  Future<void> _info(BuildContext context, Wine wine) async {
    final store = MiruvorScope.of(context);
    final action = await showModalBottomSheet<int>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (ctx) => SheetBody('와인 정보', [
              WineRow(wine,
                  height: 100,
                  subtitle: [wine.producer, placeOf(wine)]
                      .whereType<String>()
                      .where((v) => v.isNotEmpty)
                      .join(' · ')),
              const SizedBox(height: 12),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, 1),
                  child: const Text('셀러에 입고')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, 2),
                        child: Text(wine.isWishlisted ? '찜 해제' : '위시리스트'))),
                const SizedBox(width: 10),
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, 3),
                        child: const Text('외부 시음')))
              ]),
              const SizedBox(height: 10),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, 4),
                  child: const Text('가격 확인')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, 5),
                  child: const Text('와인 상세'))
            ]));
    if (!context.mounted) return;
    switch (action) {
      case 1:
        final id = await receiveWine(context, wine);
        if (id != null && context.mounted) onStock(id);
      case 2:
        try {
          await store.setWishlist(wine.id, !wine.isWishlisted);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('위시리스트를 수정하지 못했습니다.')));
          }
        }
      case 3:
        await Navigator.push<void>(
            context,
            MaterialPageRoute(
                builder: (_) => AddTastingNotePage(
                    initialWineId: wine.id, external: true)));
      case 4:
        await checkProduct(context, wine);
      case 5:
        await Navigator.push<void>(context,
            MaterialPageRoute(builder: (_) => WineDetailPage(wine: wine)));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Wine>>(
      stream: MiruvorScope.of(context).watchWines(),
      builder: (context, snap) {
        final wish = (snap.data ?? [])
            .where((w) => !w.isArchived && w.isWishlisted)
            .toList();
        return ListView(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            children: [
              const Center(child: ScannerArt()),
              const SizedBox(height: 22),
              const Text('어떤 와인인가요?',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center),
              const SizedBox(height: 6),
              const Text('와인 라벨을 찍거나 사진을 불러오세요.',
                  style: caption, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              ScanButtons((src) => _find(context, src)),
              const SizedBox(height: 6),
              Center(
                  child: TextButton(
                      onPressed: () => _find(context),
                      child:
                          const Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('이름으로 찾기', style: TextStyle(color: ink)),
                        SizedBox(width: 8),
                        PixelIcon(Glyph.next, size: 11, color: muted)
                      ]))),
              const SizedBox(height: 22),
              Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text.rich(
                        TextSpan(text: '위시리스트 ', style: subheading, children: [
                      TextSpan(
                          text: '${wish.length}',
                          style: const TextStyle(color: burgundy, fontSize: 15))
                    ])),
                    TextButton(
                        onPressed: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => Scaffold(
                                    appBar:
                                        AppBar(title: const Text('전체 와인 기록')),
                                    body: const CellarPage()))),
                        child: const Text('전체 와인 기록', style: caption))
                  ]),
              if (wish.isEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                        snap.hasError
                            ? '목록을 불러오지 못했습니다.'
                            : '마셔 보고 싶은 와인을 담아 두세요.',
                        style: caption)),
              for (final w in wish) ...[
                if (w != wish.first) const Divider(),
                WineRow(w, onTap: () => _info(context, w))
              ]
            ]);
      });
}
