import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/core/labels/dailyshot.dart';
import 'package:miruvor/core/labels/label_client.dart';
import 'package:miruvor/core/media/bottle_portrait.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/core/store/miruvor_store.dart';
import 'package:miruvor/features/cellar/presentation/label_settings.dart';
import 'package:miruvor/features/shared/presentation/wine_row.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> checkProduct(BuildContext context, Wine wine, {Dailyshot? shop}) =>
    showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => ProductSheet(wine, shop ?? Dailyshot()));

Future<WineProduct?> pickProduct(BuildContext context, Wine draft,
        {Dailyshot? shop}) =>
    showModalBottomSheet<WineProduct>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) =>
            ProductSheet(draft, shop ?? Dailyshot(), picking: true));

class ProductSheet extends StatefulWidget {
  const ProductSheet(this.wine, this.shop, {this.picking = false, super.key});
  final bool picking;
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
  List<ProductCandidate> candidates = const [];
  Uint8List? pixels;
  @override
  void initState() {
    super.initState();
    final source = dailyshotUrl(widget.wine.portraitSource ?? '');
    if (source != null) {
      link.text = source.pathSegments.last;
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

  Future<void> _byName() async {
    if (loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      error = null;
      candidates = const [];
    });
    try {
      final results = await widget.shop.search(widget.wine.name!);
      if (!mounted) return;
      candidates = results;
      if (results.isEmpty) {
        error = '이 이름으로 찾은 상품이 없습니다. 상품 번호를 입력하거나 AI 검색을 이용하세요.';
      }
    } catch (_) {
      if (mounted) error = '데일리샷 검색 결과를 불러오지 못했습니다. 상품 번호로 다시 확인하세요.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _load(bool search) async {
    if (loading) return;
    FocusScope.of(context).unfocus();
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
          : dailyshotInput(link.text);
      if (!mounted) return;
      if (url == null) {
        throw LabelError(search
            ? 'AI가 출처를 확인한 상품이 없습니다. 이름이나 상품 번호로 확인하세요.'
            : '상품 번호(예: 9576) 또는 데일리샷 상품 주소를 입력하세요.');
      }
      link.text = url.pathSegments.last;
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
        candidates = const [];
        pixels = sprite;
        savePrice = product.price != null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => error = e is LabelError
            ? e.message
            : e is FormatException
                ? '와인 상품 정보를 확인하지 못했습니다. 상품 번호와 판매 페이지를 확인하세요.'
                : '데일리샷에 연결하지 못했습니다. 인터넷 연결을 확인하세요.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _save() async {
    final product = result!;
    if (saving) return;
    final WineProduct selection = (
      source: product.url.toString(),
      name: product.name,
      pixels: pixels,
      price: savePrice ? product.price : null,
      volumeMl: product.ml
    );
    if (widget.picking) {
      Navigator.pop(context, selection);
      return;
    }
    setState(() => saving = true);
    try {
      await MiruvorScope.of(context).saveProduct(widget.wine.id, selection);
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
    return SheetBody(widget.picking ? '데일리샷 상품 찾기' : '가격 확인', [
      if (!widget.picking ||
          widget.wine.name != null ||
          widget.wine.imagePath != null)
        WineRow(widget.wine,
            subtitle: widget.wine.producer ?? placeOf(widget.wine)),
      if (loading) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 12),
        const Text('데일리샷 상품과 병 사진 확인 중…')
      ] else if (p == null) ...[
        const SizedBox(height: 12),
        TextField(
            controller: link,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(false),
            decoration: const InputDecoration(
                labelText: '데일리샷 상품 번호 또는 주소',
                hintText: '예: 9576 · 전체 링크 붙여넣기 가능')),
        const SizedBox(height: 12),
        FilledButton(onPressed: () => _load(false), child: const Text('상품 확인')),
        if (widget.wine.name != null) ...[
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _byName, child: const Text('와인 이름으로 검색')),
          if (candidates.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('종류와 상품 번호를 확인하고 선택하세요.', style: caption),
            for (final candidate in candidates)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(candidate.name),
                  subtitle: Text('상품 번호 ${candidate.url.pathSegments.last}'),
                  trailing: const PixelIcon(Glyph.next, size: 12),
                  onTap: () {
                    link.text = candidate.url.pathSegments.last;
                    _load(false);
                  })
          ],
          TextButton(
              onPressed: () => _load(true),
              child: const Text('AI로 데일리샷 상품 찾기 · 유료')),
        ],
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
                      '데일리샷 · ${p.url.pathSegments.last}',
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
            child: Text(saving
                ? '저장 중'
                : widget.picking
                    ? '이 상품 선택'
                    : '같은 상품으로 연결')),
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
