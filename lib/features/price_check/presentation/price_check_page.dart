import 'package:flutter/material.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/core/database/app_database.dart';
import 'package:miruvor/core/models/price_observation.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/core/utils/formatters.dart';
import 'package:miruvor/features/cellar/presentation/wine_flow.dart';
import 'package:miruvor/features/cellar/presentation/wine_detail_page.dart';
import 'package:miruvor/features/price_check/presentation/product_sheet.dart';
import 'package:miruvor/features/shared/presentation/wine_row.dart';

class Deal {
  const Deal(this.wine, this.price, this.previous);
  final Wine wine;
  final PriceObservation price;
  final int? previous;
  int get drop => previous == null
      ? 0
      : ((previous! - price.price) * 100 / previous!).round();

  // Compare observations for the same wine, listing and known volume only.
  static List<Deal> rank(
      List<WineEntry> catalog, List<PriceObservation> prices, DateTime now) {
    final result = <Deal>[];
    final byId = <String, List<PriceObservation>>{};
    for (final p in prices) {
      if (p.observedAt.isAfter(now) ||
          now.difference(p.observedAt).inDays >= 90) {
        continue;
      }
      byId.putIfAbsent(p.wineId, () => []).add(p);
    }
    for (final e in catalog) {
      final wine = e.wine;
      final list = byId[wine.id];
      if (list == null || wine.isArchived) continue;
      list.sort((a, b) => b.observedAt.compareTo(a.observedAt));
      final seen = <Object>{};
      for (final p in list) {
        if (!seen.add((p.sourceName, p.url, p.volumeMl)) ||
            p.price <= 0 ||
            p.isInStock == false ||
            now.difference(p.observedAt).inDays >= 7) {
          continue;
        }
        final baseline = p.volumeMl == null
            ? null
            : list
                .where((o) =>
                    o.observedAt.isBefore(p.observedAt) &&
                    o.sourceName == p.sourceName &&
                    o.url == p.url &&
                    o.volumeMl == p.volumeMl &&
                    o.isInStock != false &&
                    o.price > 0)
                .firstOrNull
                ?.price;
        result.add(Deal(wine, p, baseline));
      }
    }
    result.sort((a, b) {
      final d = b.drop.clamp(0, 100).compareTo(a.drop.clamp(0, 100));
      return d != 0 ? d : b.price.observedAt.compareTo(a.price.observedAt);
    });
    final ids = <String>{};
    return result.where((d) => ids.add(d.wine.id)).toList();
  }
}

class PriceCheckPage extends StatelessWidget {
  const PriceCheckPage({required this.onStock, super.key});
  final ValueChanged<String> onStock;
  Future<void> _pick(BuildContext context) async {
    final wine = await chooseWine(context, WineUse.price);
    if (context.mounted && wine != null) await checkProduct(context, wine);
  }

  Future<void> _open(BuildContext context, Wine wine, Deal? deal) async {
    final p = deal?.price;
    final choice = await showModalBottomSheet<int>(
        useSafeArea: true,
        isScrollControlled: true,
        context: context,
        builder: (ctx) => SheetBody('가격 확인', [
              WineRow(wine, height: 90),
              if (p != null) ...[
                Text(won(p.price),
                    style: subheading.copyWith(color: burgundy, fontSize: 24)),
                Text(
                    '${p.sourceName} · ${formatDate(p.observedAt)} · ${p.volumeMl == null ? '용량 미상' : '${p.volumeMl} mL'}',
                    style: caption),
                if (deal!.previous != null)
                  Text('같은 상품·용량 직전 기록 ${won(deal.previous!)}'),
                if (p.note != null) Text(p.note!, style: caption),
              ],
              const SizedBox(height: 14),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, 1),
                  child: const Text('데일리샷에서 확인')),
              const SizedBox(height: 10),
              OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, 2),
                  child: const Text('셀러에 입고')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, 3),
                  child: const Text('와인 상세 · 가격 기록'))
            ]));
    if (!context.mounted) return;
    switch (choice) {
      case 1:
        await checkProduct(context, wine);
      case 2:
        final id = await receiveWine(context, wine);
        if (id != null && context.mounted) onStock(id);
      case 3:
        await Navigator.push<void>(context,
            MaterialPageRoute(builder: (_) => WineDetailPage(wine: wine)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = MiruvorScope.of(context);
    return StreamBuilder<List<WineEntry>>(
        stream: store.watchCatalog(),
        builder: (ctx, w) {
          return StreamBuilder<List<PriceObservation>>(
              stream: store.watchPriceObservations(),
              builder: (ctx, price) {
                if (price.hasError || w.hasError) {
                  return const Center(child: Text('가격을 불러오지 못했습니다.'));
                }
                final catalog = w.data ?? [];
                final deals =
                    Deal.rank(catalog, price.data ?? [], DateTime.now());
                final feature = deals.firstOrNull;
                final wish = catalog
                    .map((e) => e.wine)
                    .where((v) => v.isWishlisted && v.id != feature?.wine.id)
                    .toList();
                final others = deals.skip(1).where((d) => !d.wine.isWishlisted);
                Widget row(Wine wine) {
                  final d =
                      deals.where((d) => d.wine.id == wine.id).firstOrNull;
                  return Column(children: [
                    WineRow(wine,
                        subtitle: d == null
                            ? '저장한 최근 가격 없음'
                            : '${won(d.price.price)} · ${formatDate(d.price.observedAt)}',
                        trailing: d != null && d.drop > 0
                            ? Text('−${d.drop}%',
                                style: subheading.copyWith(
                                    color: burgundy, fontSize: 15))
                            : null,
                        onTap: () => _open(context, wine, d)),
                    const Divider()
                  ]);
                }

                return ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    children: [
                      Row(children: [
                        const Expanded(
                            child: Text('오늘의 가격 비교', style: subheading)),
                        if (feature != null)
                          TextButton(
                              onPressed: () => _pick(context),
                              child: const Text('다른 와인'))
                      ]),
                      const SizedBox(height: 20),
                      if (feature == null) ...[
                        const Center(
                            child: PixelIcon(Glyph.deal,
                                size: 48, color: burgundy)),
                        const SizedBox(height: 18),
                        const Text('와인을 골라 데일리샷 가격을 확인하세요.',
                            style: caption, textAlign: TextAlign.center)
                      ] else
                        Row(children: [
                          Container(
                              width: 100,
                              height: 156,
                              color: const Color(0xfff1efe6),
                              alignment: Alignment.center,
                              child:
                                  PixelBottle(wine: feature.wine, height: 124)),
                          const SizedBox(width: 16),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(
                                    [
                                      feature.price.sourceName,
                                      if (feature.price.volumeMl != null)
                                        '${feature.price.volumeMl} mL'
                                    ].join(' · '),
                                    style: caption),
                                Text(nameOf(feature.wine), style: subheading),
                                const SizedBox(height: 8),
                                Text(won(feature.price.price),
                                    style: subheading.copyWith(
                                        fontSize: 24, color: burgundy)),
                                if (feature.drop > 0)
                                  Text('직전 대비 ${feature.drop}% 하락',
                                      style: const TextStyle(color: burgundy)),
                                Text(
                                    '${formatDate(feature.price.observedAt)} 확인',
                                    style: caption)
                              ]))
                        ]),
                      const SizedBox(height: 24),
                      FilledButton(
                          onPressed: feature == null
                              ? () => _pick(context)
                              : () => _open(context, feature.wine, feature),
                          child: const Text('가격 확인')),
                      const SizedBox(height: 32),
                      const Text('위시리스트 특가', style: subheading),
                      if (wish.isEmpty)
                        const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child:
                                Text('비교할 다른 위시리스트 와인이 없습니다.', style: caption)),
                      for (final v in wish) row(v),
                      if (others.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        const Text('최근 확인한 가격', style: subheading),
                        for (final d in others) row(d.wine)
                      ],
                      const SizedBox(height: 18),
                      const Text(
                          '최근 7일간 저장한 가격입니다. 같은 판매처·용량의 직전 90일 내 기록과 비교하며, 실시간 재고와 가격은 판매처에서 확인하세요.',
                          style: caption)
                    ]);
              });
        });
  }
}
