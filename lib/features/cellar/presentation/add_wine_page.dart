import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:miruvor/features/cellar/presentation/portrait_picker.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/core/labels/dailyshot.dart';
import 'package:miruvor/core/store/miruvor_store.dart';
import 'package:miruvor/features/price_check/presentation/product_sheet.dart';
import 'package:miruvor/core/labels/label_client.dart';
import 'package:miruvor/core/labels/label_draft.dart';
import 'package:miruvor/core/labels/wine_lookup.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/models/wine_type.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/features/cellar/presentation/label_review.dart';
import 'package:miruvor/features/cellar/presentation/label_settings.dart';
import 'package:miruvor/features/shared/presentation/photo_picker_field.dart';

class AddWinePage extends StatefulWidget {
  const AddWinePage(
      {this.initialWine,
      this.initialPhoto,
      this.shop,
      this.onCreated,
      this.labelClient,
      super.key});
  final LabelClient? labelClient;
  final Wine? initialWine;
  final String? initialPhoto;
  final Dailyshot? shop;
  final ValueChanged<String>? onCreated;
  @override
  State<AddWinePage> createState() => _AddWinePageState();
}

class _AddWinePageState extends State<AddWinePage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _producer = TextEditingController();
  final _country = TextEditingController();
  final _region = TextEditingController();
  final _vintage = TextEditingController();
  final _grapes = TextEditingController();
  WineType? _type;
  VintageKind _vintageKind = VintageKind.unknown;
  String? _photo;
  bool _saving = false;
  WineProduct? _product;
  Uint8List? _customPortrait;
  bool _reading = false;
  bool _searching = false;
  int _photoRevision = 0;
  String? _labelError;

  @override
  void initState() {
    super.initState();
    _photo = widget.initialPhoto;
    if (_photo != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _readLabel();
      });
    }
    final wine = widget.initialWine;
    if (wine != null) {
      _name.text = wine.name ?? '';
      _producer.text = wine.producer ?? '';
      _country.text = wine.country ?? '';
      _region.text = wine.region ?? '';
      _vintage.text = wine.vintage?.toString() ?? '';
      _grapes.text = wine.grapeVarieties.join(', ');
      _type = wine.type;
      _vintageKind = wine.vintageKind;
      _photo = wine.imagePath;
      _customPortrait = wine.customPortrait;
    }
  }

  Wine get _draft => Wine(
      id: widget.initialWine?.id ?? '',
      name: _text(_name),
      producer: _text(_producer),
      type: _type,
      vintage:
          _vintageKind == VintageKind.year ? int.tryParse(_vintage.text) : null,
      country: _text(_country),
      imagePath: _photo,
      customPortrait: _customPortrait,
      portrait: _product?.pixels ?? widget.initialWine?.portrait);

  Future<void> _choosePortrait() async {
    FocusScope.of(context).unfocus();
    final pixels = await choosePortrait(context);
    if (mounted && pixels != null) setState(() => _customPortrait = pixels);
  }

  Future<void> _chooseProduct() async {
    FocusScope.of(context).unfocus();
    final selected = await pickProduct(context, _draft, shop: widget.shop);
    if (!mounted || selected == null) return;
    setState(() {
      if (_text(_name) == null || _text(_name) == _product?.name) {
        _name.text = selected.name;
      }
      _product = selected;
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _producer, _country, _region, _vintage, _grapes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(widget.initialWine == null ? '와인 등록' : '와인 정보 수정')),
        body: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(widget.initialWine == null
                        ? '사진, 이름 또는 데일리샷 상품 번호로 등록하세요.'
                        : '이름이나 사진 중 하나만 있어도 저장할 수 있습니다.'),
                    const SizedBox(height: 12),
                    PhotoPickerField(
                        imagePath: _photo,
                        onImageSelected: (path) {
                          if (!mounted) return;
                          setState(() {
                            _photo = path;
                            _product = null;
                            _photoRevision++;
                            _labelError = null;
                          });
                        }),
                    if (_photo != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _reading || _saving ? null : _readLabel,
                        icon: _reading
                            ? const SizedBox.square(
                                dimension: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.document_scanner_outlined),
                        label: Text(_reading
                            ? (_searching ? '웹에서 정보 확인 중…' : '라벨 읽는 중…')
                            : 'AI로 라벨 읽기'),
                      ),
                    ] else
                      const Text('사진을 선택하면 AI로 라벨을 읽을 수 있습니다.'),
                    const SizedBox(height: 16),
                    ListenableBuilder(
                        listenable: Listenable.merge([_name, _producer]),
                        builder: (ctx, _) => Row(children: [
                              SizedBox(
                                  width: 48,
                                  child: Center(
                                      child: PixelBottle(
                                          wine: _draft, height: 82))),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(_customPortrait != null
                                        ? '링크에서 선택한 병 그림'
                                        : _product?.name ??
                                            (widget.initialWine?.portrait !=
                                                    null
                                                ? '데일리샷 병 그림'
                                                : _photo != null
                                                    ? '사진 기반 병 그림'
                                                    : '기본 병 그림')),
                                    Wrap(children: [
                                      TextButton(
                                          onPressed: _reading || _saving
                                              ? null
                                              : _choosePortrait,
                                          child: Text(_customPortrait == null
                                              ? '링크로 병 그림 찾기'
                                              : '병 그림 변경')),
                                      if (_customPortrait != null)
                                        TextButton(
                                            onPressed: _saving
                                                ? null
                                                : () => setState(() =>
                                                    _customPortrait = null),
                                            child: const Text('기본으로 복원')),
                                      if (widget.initialWine == null)
                                        TextButton(
                                            onPressed: _reading || _saving
                                                ? null
                                                : _chooseProduct,
                                            child: Text(_product == null
                                                ? '데일리샷에서 병 찾기'
                                                : '상품 변경')),
                                    ]),
                                  ])),
                              if (_product != null)
                                IconButton(
                                    tooltip: '상품 선택 취소',
                                    icon: const Icon(Icons.close),
                                    onPressed: _saving
                                        ? null
                                        : () => setState(() => _product = null))
                            ])),
                    if (_product != null)
                      Text('${_product!.name} · 저장할 때 상품을 연결합니다.'),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _name,
                        onChanged: (_) {
                          if (_product != null) setState(() => _product = null);
                        },
                        decoration: const InputDecoration(labelText: '이름'),
                        validator: (v) =>
                            (v?.trim().isEmpty ?? true) && _photo == null
                                ? '이름 또는 사진이 필요합니다.'
                                : null),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _producer,
                        decoration: const InputDecoration(labelText: '생산자')),
                    ValueListenableBuilder(
                      valueListenable: _name,
                      builder: (context, value, _) => value.text.trim().isEmpty
                          ? const SizedBox.shrink()
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: _reading || _saving
                                    ? null
                                    : () => _readLabel(searchOnly: true),
                                icon: const Icon(Icons.travel_explore),
                                label: const Text('국가·지역·품종 빈칸 검색'),
                              ),
                            ),
                    ),
                    if (_reading && _searching) const LinearProgressIndicator(),
                    if (_reading && _searching) const Text('웹에서 와인 정보 확인 중…'),
                    if (_labelError != null) ...[
                      Text(_labelError!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                      TextButton(
                          onPressed: () => showLabelSettings(context),
                          child: const Text('API 키 설정')),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _country,
                        decoration: const InputDecoration(labelText: '국가')),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _region,
                        decoration: const InputDecoration(labelText: '지역')),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<WineType>(
                        key: ValueKey(_type),
                        initialValue: _type,
                        decoration: const InputDecoration(labelText: '종류'),
                        items: [
                          const DropdownMenuItem(
                              value: null, child: Text('미상')),
                          ...WineType.values.map((t) =>
                              DropdownMenuItem(value: t, child: Text(t.label)))
                        ],
                        onChanged: (v) => setState(() => _type = v)),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<VintageKind>(
                        key: ValueKey(_vintageKind),
                        initialValue: _vintageKind,
                        decoration: const InputDecoration(labelText: '빈티지 구분'),
                        items: const [
                          DropdownMenuItem(
                              value: VintageKind.unknown,
                              child: Text('빈티지 미상')),
                          DropdownMenuItem(
                              value: VintageKind.year, child: Text('연도')),
                          DropdownMenuItem(
                              value: VintageKind.nonVintage, child: Text('NV')),
                        ],
                        onChanged: (v) => setState(() => _vintageKind = v!)),
                    if (_vintageKind == VintageKind.year) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                          controller: _vintage,
                          decoration: const InputDecoration(labelText: '빈티지'),
                          keyboardType: TextInputType.number,
                          validator: (v) => int.tryParse(v ?? '') == null
                              ? '연도를 숫자로 입력하세요.'
                              : null),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: _grapes,
                        decoration: const InputDecoration(labelText: '포도 품종')),
                    const SizedBox(height: 20),
                    FilledButton(
                        onPressed: _saving || _reading ? null : _save,
                        child: Text(_saving
                            ? '저장 중'
                            : widget.initialWine == null
                                ? '저장'
                                : '수정 저장')),
                  ]),
            )),
      );

  Map<LabelField, String> get _current => {
        LabelField.name: _name.text.trim(),
        LabelField.producer: _producer.text.trim(),
        LabelField.country: _country.text.trim(),
        LabelField.region: _region.text.trim(),
        LabelField.type: _type?.label ?? '',
        LabelField.vintage: switch (_vintageKind) {
          VintageKind.unknown => '',
          VintageKind.nonVintage => 'NV',
          VintageKind.year => _vintage.text.trim(),
        },
        LabelField.grapes: _grapes.text.trim(),
      };

  bool _active(int revision) =>
      mounted &&
      revision == _photoRevision &&
      !_saving &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<void> _readLabel({bool searchOnly = false}) async {
    final photo = _photo;
    if ((!searchOnly && photo == null) || _reading || _saving) return;
    final revision = _photoRevision;
    final client = widget.labelClient ?? LabelClient.shared;
    FocusScope.of(context).unfocus();
    final action = await showLabelSettings(context,
        action: searchOnly ? LabelAction.search : LabelAction.scan);
    if (action == null || !_active(revision)) return;
    setState(() {
      _reading = true;
      _searching = searchOnly;
      _labelError = null;
    });
    try {
      final label = searchOnly ? const LabelDraft() : await client.scan(photo!);
      if (!_active(revision)) return;
      final before = _current;
      final identity = searchOnly
          ? LabelDraft(
              name: _text(_name),
              producer: _text(_producer),
              type: _type,
              country: _text(_country),
              region: _text(_region),
              vintage: before[LabelField.vintage]!.isEmpty
                  ? null
                  : before[LabelField.vintage],
            )
          : label;
      final query = WineLookup(identity, {
        if (label.country == null && _text(_country) == null) 'country',
        if (label.region == null && _text(_region) == null) 'region',
        if (label.grapes.isEmpty && _text(_grapes) == null) 'grapes',
      });
      WineFacts? facts;
      String? notice;
      bool conflicts(String? existing, String? scanned) =>
          existing != null &&
          scanned != null &&
          existing.toLowerCase() != scanned.toLowerCase();
      final mismatch = conflicts(_text(_name), label.name) ||
          conflicts(_text(_producer), label.producer);
      if (action == LabelAction.scanAndSearch && mismatch && query.canSearch) {
        notice = '입력값과 라벨이 달라 검색을 건너뛰었습니다. 이름과 생산자를 확인한 뒤 빈칸을 검색해 주세요.';
      } else if ((searchOnly || action == LabelAction.scanAndSearch) &&
          query.canSearch) {
        setState(() => _searching = true);
        try {
          facts = await client.lookup(query);
          if (facts.sources.isEmpty) {
            notice = '이 와인의 빈칸을 뒷받침할 웹 출처를 찾지 못했습니다.';
          }
        } on LabelError catch (e) {
          notice = '웹 검색 실패 · ${e.message}';
        } catch (_) {
          notice = '웹 검색을 완료하지 못했습니다.';
        }
        if (!_active(revision)) return;
        final now = _current;
        if (before.keys.any((key) => before[key] != now[key])) {
          facts = null;
          notice = '검색 중 입력이 바뀌어 웹 결과를 제외했습니다. 다시 검색해 주세요.';
        }
      }
      if (searchOnly && facts == null && notice == null) {
        throw const LabelError('이름을 입력하고 국가·지역·품종 중 빈칸이 있을 때 검색해 주세요.');
      }
      final draft = LabelDraft(
        name: label.name,
        producer: label.producer,
        vintage: label.vintage,
        type: label.type,
        country: label.country ?? facts?.values.country,
        region: label.region ?? facts?.values.region,
        grapes: label.grapes.isNotEmpty
            ? label.grapes
            : facts?.values.grapes ?? const [],
      );
      if (!mounted) return;
      setState(() => _reading = false);
      final selected = await reviewLabel(context, draft, _current,
          sources: facts?.sources ?? const {},
          notice: notice,
          searchName: query.wine.name,
          searchOnly: searchOnly);
      if (!mounted ||
          selected == null ||
          revision != _photoRevision ||
          _saving) {
        return;
      }
      setState(() {
        if (selected.contains(LabelField.name)) {
          if (_name.text != draft.name) _product = null;
          _name.text = draft.name!;
        }
        if (selected.contains(LabelField.producer)) {
          _producer.text = draft.producer!;
        }
        if (selected.contains(LabelField.country)) {
          _country.text = draft.country!;
        }
        if (selected.contains(LabelField.region)) _region.text = draft.region!;
        if (selected.contains(LabelField.grapes)) {
          _grapes.text = draft.grapes.join(', ');
        }
        if (selected.contains(LabelField.type)) _type = draft.type;
        if (selected.contains(LabelField.vintage)) {
          final nv = draft.vintage == 'NV';
          _vintageKind = nv ? VintageKind.nonVintage : VintageKind.year;
          _vintage.text = nv ? '' : draft.vintage!;
        }
      });
    } catch (error) {
      if (mounted && revision == _photoRevision) {
        setState(() => _labelError =
            error is LabelError ? error.message : '인식하지 못했습니다. 직접 입력해 주세요.');
      }
    } finally {
      if (mounted && _reading) setState(() => _reading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final store = MiruvorScope.of(context);
    String? imported;
    try {
      final original = widget.initialWine;
      if (original == null &&
          _text(_name) != null &&
          widget.onCreated != null) {
        final matches = (await store.database.catalogSnapshot())
            .map((e) => e.wine)
            .where((w) =>
                !w.isArchived &&
                w.name?.trim().toLowerCase() == _text(_name)!.toLowerCase())
            .toList();
        if (!mounted) return;
        if (matches.isNotEmpty) {
          final reuse = await showDialog<Wine?>(
              context: context,
              builder: (ctx) =>
                  SimpleDialog(title: const Text('같은 이름의 와인이 있어요'), children: [
                    for (final w in matches)
                      SimpleDialogOption(
                          onPressed: () => Navigator.pop(ctx, w),
                          child: Text(
                              '${w.displayName} ${w.displayVintage}\n${w.producer ?? '생산자 미상'} · 기존 기록 사용${_product == null ? '' : ' 및 선택 상품 연결'}${_customPortrait == null ? '' : ' · 선택한 그림 적용'}')),
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, const Wine(id: '')),
                        child: const Text('새 와인으로 저장'))
                  ]));
          if (!mounted) return;
          if (reuse == null) {
            setState(() => _saving = false);
            return;
          }
          if (reuse.id.isNotEmpty) {
            if (_product != null || _customPortrait != null) {
              await store.applySelection(reuse.id,
                  product: _product, customPortrait: _customPortrait);
            }
            if (!mounted) return;
            widget.onCreated!(reuse.id);
            Navigator.pop(context, true);
            return;
          }
        }
      }
      var photo = _photo;
      if (photo != null && photo != original?.imagePath) {
        photo = imported = await store.importImage(photo, prefix: 'wine');
      }
      final grapes = _grapes.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final vintage =
          _vintageKind == VintageKind.year ? int.parse(_vintage.text) : null;
      if (original == null) {
        final wineId = await store.createWine(
            name: _text(_name),
            producer: _text(_producer),
            country: _text(_country),
            region: _text(_region),
            vintage: vintage,
            vintageKind: _vintageKind,
            type: _type,
            grapeVarieties: grapes,
            imagePath: photo,
            customPortrait: _customPortrait,
            product: _product);
        widget.onCreated?.call(wineId);
      } else {
        await store.saveWine(Wine(
            id: original.id,
            name: _text(_name),
            producer: _text(_producer),
            country: _text(_country),
            region: _text(_region),
            vintage: vintage,
            vintageKind: _vintageKind,
            type: _type,
            grapeVarieties: grapes,
            imagePath: photo,
            customPortrait: _customPortrait,
            isArchived: original.isArchived,
            isWishlisted: original.isWishlisted));
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      await store.discardImage(imported);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('저장하지 못했습니다. 입력 내용을 확인해 주세요.')));
    }
  }

  String? _text(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();
}
