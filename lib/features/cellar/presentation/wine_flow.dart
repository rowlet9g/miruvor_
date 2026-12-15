import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/features/price_check/presentation/product_sheet.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/models/wine_filter.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/features/cellar/presentation/add_wine_page.dart';
import 'package:miruvor/features/shared/presentation/wine_row.dart';

class ScanButtons extends StatelessWidget {
  const ScanButtons(this.pick, {super.key});
  final ValueChanged<ImageSource> pick;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
            child: FilledButton.icon(
                onPressed: () => pick(ImageSource.camera),
                icon: const PixelIcon(Glyph.lens, size: 16, color: paper),
                label: const Text('카메라'))),
        const SizedBox(width: 10),
        Expanded(
            child: OutlinedButton.icon(
                onPressed: () => pick(ImageSource.gallery),
                icon: const PixelIcon(Glyph.album, size: 16, color: ink),
                label: const Text('앨범')))
      ]);
}

Future<Wine?> registerWine(BuildContext context,
    [ImageSource? source, bool offerProduct = true]) async {
  final store = MiruvorScope.of(context);
  String? path;
  if (source != null) {
    try {
      final photo = await ImagePicker()
          .pickImage(source: source, imageQuality: 88, maxWidth: 2400);
      if (photo == null || !context.mounted) return null;
      path = photo.path;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('사진을 열 수 없습니다. 카메라와 앨범 권한을 확인하세요.')));
      }
      return null;
    }
  }
  String? id;
  bool product = false;
  await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => AddWinePage(
              initialPhoto: path,
              onProduct: offerProduct ? () => product = true : null,
              onCreated: (value) => id = value)));
  if (id == null) return null;
  final wine = await store.findWine(id!);
  if (wine != null && product && context.mounted) {
    await checkProduct(context, wine);
    return store.findWine(id!);
  }
  return wine;
}

enum WineUse { intake, external, price }

Future<Wine?> chooseWine(BuildContext context, WineUse use) async {
  final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _Picker(use));
  if (!context.mounted || result == null) return null;
  if (result is Wine) return result;
  return registerWine(
      context, result is ImageSource ? result : null, use != WineUse.price);
}

class _Picker extends StatefulWidget {
  const _Picker(this.use);
  final WineUse use;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  String query = '';
  bool wish = false;
  @override
  Widget build(BuildContext context) {
    final title = switch (widget.use) {
      WineUse.intake => '와인 입고',
      WineUse.external => '외부 시음',
      WineUse.price => '가격 확인'
    };
    return FractionallySizedBox(
        heightFactor: .91,
        child: Padding(
            padding: EdgeInsets.fromLTRB(
                20, 12, 20, MediaQuery.viewInsetsOf(context).bottom + 12),
            child: StreamBuilder<List<Wine>>(
                stream: MiruvorScope.of(context).watchWines(),
                builder: (ctx, snapshot) {
                  final filter = WineFilter(query: query);
                  final wines = (snapshot.data ?? [])
                      .where((w) =>
                          !w.isArchived &&
                          (!wish || w.isWishlisted) &&
                          filter.matches(w, null))
                      .toList();
                  return ListView(children: [
                    Row(children: [
                      Expanded(
                          child: Text(title,
                              style: titleFont.copyWith(fontSize: 20))),
                      IconButton(
                          tooltip: '닫기',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context))
                    ]),
                    const SizedBox(height: 12),
                    ScanButtons((src) => Navigator.pop(context, src)),
                    TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('이름으로 찾기 · 직접 입력')),
                    const Divider(),
                    SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: wish,
                        title: const Text('위시리스트에서 선택'),
                        onChanged: (v) => setState(() => wish = v)),
                    TextField(
                        decoration: const InputDecoration(
                            hintText: '기록한 와인 검색',
                            prefixIcon: Icon(Icons.search)),
                        onChanged: (q) => setState(() => query = q)),
                    if (snapshot.hasError)
                      const Text('기록을 불러올 수 없습니다.')
                    else if (wines.isEmpty)
                      const Padding(
                          padding: EdgeInsets.only(top: 24),
                          child: Text('조건에 맞는 기록이 없습니다.', style: caption)),
                    for (final w in wines)
                      WineRow(w,
                          subtitle: [w.producer, w.country]
                              .whereType<String>()
                              .join(' · '),
                          onTap: () => Navigator.pop(context, w))
                  ]);
                })));
  }
}

Future<String?> receiveWine(BuildContext context, Wine wine, {int? slot}) =>
    showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => _Intake(wine, slot));

class _Intake extends StatefulWidget {
  const _Intake(this.wine, this.slot);
  final Wine wine;
  final int? slot;
  @override
  State<_Intake> createState() => _IntakeState();
}

class _IntakeState extends State<_Intake> {
  final qty = TextEditingController(text: '1'),
      cost = TextEditingController(),
      location = TextEditingController(),
      volume = TextEditingController();
  bool gift = false, remove = true, busy = false;
  String? error;
  @override
  void dispose() {
    for (final c in [qty, cost, location, volume]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !busy,
      child: SheetBody('셀러에 입고', [
        WineRow(widget.wine, height: 85),
        const SizedBox(height: 12),
        DropdownButtonFormField<bool>(
            initialValue: false,
            decoration: const InputDecoration(labelText: '입고 방식'),
            items: const [
              DropdownMenuItem(value: false, child: Text('구매')),
              DropdownMenuItem(value: true, child: Text('선물'))
            ],
            onChanged: (v) => setState(() => gift = v!)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
              child: TextField(
                  controller: qty,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '수량'))),
          if (!gift) ...[
            const SizedBox(width: 10),
            Expanded(
                flex: 2,
                child: TextField(
                    controller: cost,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: '병당 가격 · 원', hintText: '선택')))
          ]
        ]),
        const SizedBox(height: 16),
        TextField(
            controller: location,
            decoration:
                const InputDecoration(labelText: '보관 위치', hintText: '선택')),
        const SizedBox(height: 16),
        TextField(
            controller: volume,
            keyboardType: TextInputType.number,
            decoration:
                const InputDecoration(labelText: '병 용량 (mL)', hintText: '선택')),
        if (widget.wine.isWishlisted)
          CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('입고 후 위시리스트에서 빼기'),
              value: remove,
              onChanged: (v) => setState(() => remove = v!)),
        if (error != null)
          Text(error!, style: const TextStyle(color: burgundy)),
        const SizedBox(height: 18),
        FilledButton(onPressed: busy ? null : _save, child: const Text('입고 완료'))
      ]));
  Future<void> _save() async {
    if (busy) return;
    final n = int.tryParse(qty.text);
    final price = gift || cost.text.trim().isEmpty
        ? null
        : int.tryParse(cost.text.replaceAll(',', '')) ?? -1;
    final ml =
        volume.text.trim().isEmpty ? null : int.tryParse(volume.text) ?? -1;
    if (n == null ||
        n < 1 ||
        n > 999 ||
        (price != null && (price < 0 || price > 9999999999)) ||
        (ml != null && ml <= 0)) {
      setState(() => error = '수량은 1~999병, 가격은 0원 이상, 용량은 양수로 입력하세요.');
      return;
    }
    setState(() => busy = true);
    try {
      final id = await MiruvorScope.of(context).receiveStock(
          wineId: widget.wine.id,
          gift: gift,
          quantity: n,
          unitPrice: price,
          location: location.text,
          preferredSlot: widget.slot,
          removeWish: widget.wine.isWishlisted && remove,
          volumeMl: ml);
      if (mounted) Navigator.pop(context, id);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = '저장할 수 없습니다. 입력을 확인해 주세요.';
        });
      }
    }
  }
}
