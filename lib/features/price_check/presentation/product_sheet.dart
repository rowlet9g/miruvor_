import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/core/labels/dailyshot.dart';
import 'package:miruvor/core/labels/label_client.dart';
import 'package:miruvor/core/media/bottle_portrait.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/features/cellar/presentation/label_settings.dart';
import 'package:miruvor/features/shared/presentation/wine_row.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> checkProduct(BuildContext context, Wine wine, {Dailyshot? shop}) =>
    showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => ProductSheet(wine, shop ?? Dailyshot()));

class ProductSheet extends StatefulWidget {
  const ProductSheet(this.wine, this.shop, {super.key});
  final Wine wine;
  final Dailyshot shop;
  @override
  State<ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<ProductSheet> {
  final link = TextEditingController();
  bool loading = false, savePrice = true, saving = false;
  String? error;
  Listing? result;
  Uint8List? pixels;
  @override
  void initState() {
    super.initState();
    link.text = widget.wine.portraitSource ?? '';
    if (dailyshotUrl(link.text) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(false);
      });
    }
  }

  @override
  void dispose() {
    link.dispose();
    super.dispose();
  }

  Future<void> _load(bool search) async {
    if (loading) return;
    if (search) {
      final action =
          await showLabelSettings(context, action: LabelAction.product);
      if (action != LabelAction.product || !mounted) return;
    }
    setState(() {
      loading = true;
      result = null;
      error = null;
      pixels = null;
    });
    try {
      final url = search
          ? await LabelClient.shared.product(widget.wine)
          : dailyshotUrl(link.text);
      if (!mounted) return;
      if (url == null) {
        throw LabelError(search
            ? '일치하는 상품을 찾지 못했습니다. 상품 주소를 직접 입력하세요.'
            : 'https://dailyshot.co/m/item/숫자 형식의 상품 주소를 입력하세요.');
      }
      link.text = url.toString();
      final product = await widget.shop.load(url);
      if (!mounted) return;
      Uint8List? sprite;
      if (product.image != null) {
        try {
          sprite = await makePortrait(await widget.shop.photo(product.image!));
        } catch (_) {
          /* A missing picture never invalidates a verified price. */
        }
      }
      if (!mounted) return;
      setState(() {
        result = product;
        pixels = sprite;
        savePrice = product.price != null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => error = e is LabelError
            ? e.message
            : '데일리샷 상품을 확인할 수 없습니다. 주소나 인터넷 연결을 확인하세요.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _save() async {
    final product = result!;
    if (saving) return;
    setState(() => saving = true);
    try {
      await MiruvorScope.of(context).saveProduct(
          wineId: widget.wine.id,
          source: product.url.toString(),
          pixels: pixels,
          price: savePrice ? product.price : null,
          volumeMl: product.ml,
          note: '상품 최저가 · ${product.name} · 매장별 조건 확인');
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = '저장하지 못했습니다.';
        });
      }
    }
  }

  Future<void> _clear() async {
    try {
      await MiruvorScope.of(context).clearProduct(widget.wine.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => error = '연결을 해제하지 못했습니다.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = result;
    final valid = p?.price != null;
    return SheetBody('가격 확인', [
      WineRow(widget.wine,
          subtitle: widget.wine.producer ?? placeOf(widget.wine)),
      if (loading) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 12),
        const Text('데일리샷 상품과 병 사진 확인 중…')
      ] else if (p == null) ...[
        FilledButton(
            onPressed: () => _load(true), child: const Text('AI로 데일리샷 상품 찾기')),
        const SizedBox(height: 12),
        const Text('상품 주소를 입력하면 API 없이도 확인할 수 있습니다.', style: caption),
        const SizedBox(height: 14),
        TextField(
            controller: link,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
                labelText: '데일리샷 상품 주소',
                hintText: 'https://dailyshot.co/m/item/…')),
        const SizedBox(height: 12),
        OutlinedButton(
            onPressed: () => _load(false), child: const Text('주소로 확인')),
      ] else ...[
        const Divider(),
        const SizedBox(height: 16),
        Row(children: [
          if (pixels != null) ...[
            PixelBottle(pixels: pixels, height: 112),
            const SizedBox(width: 18)
          ],
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(p.name, style: subheading),
                Text(
                    [
                      '데일리샷',
                      if (p.ml != null) '${p.ml} mL',
                      if (p.sellers != null) '판매처 ${p.sellers}곳'
                    ].join(' · '),
                    style: caption),
                Text(valid ? '최저 ${won(p.price!)}' : '판매가 확인 불가',
                    style: subheading.copyWith(color: burgundy)),
                if (valid &&
                    p.displayPrice != null &&
                    p.displayPrice != p.price)
                  Text('상품 표시가 ${won(p.displayPrice!)}', style: caption),
              ]))
        ]),
        TextButton(
            onPressed: () async {
              try {
                if (await launchUrl(p.url,
                    mode: LaunchMode.externalApplication)) {
                  return;
                }
              } catch (_) {}
              if (mounted) setState(() => error = '브라우저를 열 수 없습니다.');
            },
            child: const Text('데일리샷 상품 열기 ↗')),
        if (pixels == null)
          const Text('사용할 수 있는 정면 사진이 없어 병 그림을 새로 만들지 않았습니다.', style: caption),
        const Text(
            '같은 와인인지 확인하세요. 빈티지와 용량, 매장별 가격·재고가 다를 수 있습니다. 원본 사진은 그대로 보관합니다.',
            style: caption),
        if (valid)
          CheckboxListTile(
              value: savePrice,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('최저가를 참고 가격으로 저장'),
              onChanged: (v) => setState(() => savePrice = v!)),
        const SizedBox(height: 12),
        FilledButton(
            onPressed: saving ? null : _save,
            child: Text(saving ? '저장 중' : '같은 상품으로 연결')),
        TextButton(
            onPressed: saving
                ? null
                : () => setState(() {
                      result = null;
                      link.clear();
                    }),
            child: const Text('다른 상품 찾기'))
      ],
      if (error != null) Text(error!, style: const TextStyle(color: burgundy)),
      if (widget.wine.portraitSource != null && !loading)
        TextButton(
            onPressed: saving ? null : _clear,
            child: const Text('상품 연결 해제 · 가격 기록 유지'))
    ]);
  }
}
