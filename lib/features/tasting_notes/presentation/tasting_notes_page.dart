import 'dart:io';

import 'package:flutter/material.dart';
import 'package:miruvor/core/models/tasting_note.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/core/store/miruvor_store.dart';
import 'package:miruvor/core/utils/formatters.dart';
import 'package:miruvor/features/shared/presentation/date_picker_field.dart';
import 'package:miruvor/features/shared/presentation/photo_picker_field.dart';

import 'package:miruvor/app/theme.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/core/database/app_database.dart';
import 'package:miruvor/features/shared/presentation/wine_row.dart';
import 'package:miruvor/features/cellar/presentation/wine_flow.dart';

class TastingNotesPage extends StatelessWidget {
  const TastingNotesPage({super.key});

  Future<void> _choose(BuildContext context, bool fromCellar) async {
    if (fromCellar) {
      final store = MiruvorScope.of(context);
      final item = await showModalBottomSheet<WineWithBottle>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (ctx) => StreamBuilder<List<WineWithBottle>>(
              stream: store.watchCellar(),
              builder: (_, snap) {
                final bottles =
                    (snap.data ?? []).where((b) => b.bottle.isInStock).toList();
                return SheetBody('셀러에서 선택', [
                  if (bottles.isEmpty) const Text('보유 중인 병이 없습니다.'),
                  for (final b in bottles)
                    WineRow(b.wine,
                        subtitle: [
                          b.bottle.storageLocation ?? '위치 미지정',
                          if (b.purchasePrice != null) won(b.purchasePrice!),
                          if (b.bottle.cellarSlot case final int n)
                            '${n ~/ 36 + 1}쪽 ${n % 36 ~/ 6 + 1}행 ${n % 6 + 1}열'
                        ].join(' · '),
                        onTap: () => Navigator.pop(ctx, b))
                ]);
              }));
      if (context.mounted && item != null) {
        await Navigator.push<void>(
            context,
            MaterialPageRoute(
                builder: (_) => AddTastingNotePage(
                    initialWineId: item.wine.id,
                    initialBottleId: item.bottle.id)));
      }
    } else {
      final wine = await chooseWine(context, WineUse.external);
      if (context.mounted && wine != null) {
        await Navigator.push<void>(
            context,
            MaterialPageRoute(
                builder: (_) => AddTastingNotePage(
                    initialWineId: wine.id, external: true)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = MiruvorScope.of(context);
    return StreamBuilder<List<Wine>>(
        stream: store.watchWines(),
        builder: (_, wineSnapshot) {
          final wines = {
            for (final wine in wineSnapshot.data ?? <Wine>[]) wine.id: wine
          };
          return StreamBuilder<List<TastingNote>>(
              stream: store.watchTastingNotes(),
              builder: (ctx, snap) {
                final notes = snap.data ?? <TastingNote>[];
                return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                    itemCount: notes.length + 1,
                    separatorBuilder: (_, i) =>
                        i == 0 ? const SizedBox(height: 4) : const Divider(),
                    itemBuilder: (ctx, i) {
                      if (i > 0) {
                        return _TastingNoteListCard(
                            note: notes[i - 1],
                            wine: wines[notes[i - 1].wineId]);
                      }
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('어디에서 마셨나요?', style: subheading),
                            const SizedBox(height: 16),
                            Row(children: [
                              Expanded(
                                  child: FilledButton(
                                      onPressed: () => _choose(context, true),
                                      child: const Text('내 셀러에서'))),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: OutlinedButton(
                                      onPressed: () => _choose(context, false),
                                      child: const Text('외부 시음')))
                            ]),
                            const SizedBox(height: 40),
                            Row(children: [
                              const Text('시음 일지', style: subheading),
                              const SizedBox(width: 8),
                              Text('${notes.length}',
                                  style: const TextStyle(
                                      color: burgundy,
                                      fontWeight: FontWeight.bold))
                            ]),
                            if (notes.isEmpty)
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 18),
                                  child: Text(
                                      snap.hasError
                                          ? '시음 일지를 불러오지 못했습니다.'
                                          : '첫 모금의 인상을 남겨 보세요.',
                                      style: caption))
                          ]);
                    });
              });
        });
  }
}

class _TastingNoteListCard extends StatelessWidget {
  const _TastingNoteListCard({required this.note, required this.wine});
  final TastingNote note;
  final Wine? wine;
  @override
  Widget build(BuildContext context) {
    final source = note.externalTasting == true
        ? '외부 시음'
        : note.bottleId != null || note.externalTasting == false
            ? '내 셀러'
            : null;
    return InkWell(
        onTap: () => _editNote(context),
        child: Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 20),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(
                        [formatDate(note.tastedAt), if (source != null) source]
                            .join(' · '),
                        style: caption)),
                if (note.rating case final double score)
                  Semantics(
                      label: note.displayRating,
                      child: Row(children: [
                        if (score % 1 != 0) Text('$score ', style: caption),
                        for (int i = 1; i <= 5; i++)
                          Padding(
                              padding: const EdgeInsets.only(left: 3),
                              child: PixelIcon(Glyph.star,
                                  color: score >= i
                                      ? burgundy
                                      : const Color(0xffd2cdc1),
                                  size: 12))
                      ])),
                PopupMenuButton<_TastingNoteAction>(
                    tooltip: '노트 작업',
                    iconSize: 18,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 90),
                    onSelected: (action) => action == _TastingNoteAction.edit
                        ? _editNote(context)
                        : _deleteNote(context),
                    itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: _TastingNoteAction.edit,
                              child: Text('수정')),
                          PopupMenuItem(
                              value: _TastingNoteAction.delete,
                              child: Text('삭제'))
                        ])
              ]),
              Text(wine == null ? '알 수 없는 와인' : nameOf(wine!),
                  style: subheading.copyWith(fontSize: 16)),
              const SizedBox(height: 7),
              if (note.imagePath != null)
                Image.file(File(note.imagePath!),
                    height: 125,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              if (note.memo != null)
                Text(note.memo!,
                    style: const TextStyle(fontSize: 15, height: 1.65)),
              if (note.aroma != null) Text('향 · ${note.aroma}'),
              if (note.palate != null) Text('맛 · ${note.palate}'),
              if (note.pairing != null) Text('페어링 · ${note.pairing}')
            ])));
  }

  Future<void> _editNote(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => AddTastingNotePage(initialNote: note),
      ),
    );
  }

  Future<void> _deleteNote(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('테이스팅 노트 삭제'),
          content: const Text('이 노트를 삭제합니다.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('삭제'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    await MiruvorScope.of(context).deleteTastingNote(note.id);
  }
}

enum _TastingNoteAction { edit, delete }

class AddTastingNotePage extends StatefulWidget {
  const AddTastingNotePage(
      {this.initialNote,
      this.initialWineId,
      this.initialBottleId,
      this.external = false,
      super.key});

  final TastingNote? initialNote;
  final String? initialWineId;
  final String? initialBottleId;
  final bool external;

  @override
  State<AddTastingNotePage> createState() => AddTastingNotePageState();
}

class AddTastingNotePageState extends State<AddTastingNotePage> {
  final _formKey = GlobalKey<FormState>();
  final _pairingController = TextEditingController();
  final _aromaController = TextEditingController();
  final _palateController = TextEditingController();
  final _memoController = TextEditingController();
  final _ratingController = TextEditingController();

  DateTime? _tastedAt;
  String? _wineId;
  String? _selectedImagePath;
  bool _want = false;
  bool _isSaving = false;
  bool get _isEditing => widget.initialNote != null;

  @override
  void initState() {
    super.initState();

    _wineId = widget.initialWineId;
    final note = widget.initialNote;
    if (note != null) {
      _wineId = note.wineId;
      _tastedAt = note.tastedAt;
      _selectedImagePath = note.imagePath;
      _ratingController.text = note.rating?.toStringAsFixed(1) ?? '';
      _pairingController.text = note.pairing ?? '';
      _aromaController.text = note.aroma ?? '';
      _palateController.text = note.palate ?? '';
      _memoController.text = note.memo ?? '';
    }
  }

  @override
  void dispose() {
    _pairingController.dispose();
    _aromaController.dispose();
    _palateController.dispose();
    _memoController.dispose();
    _ratingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = MiruvorScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '시음 노트 수정' : '시음 기록'),
      ),
      body: StreamBuilder<List<Wine>>(
        stream: store.watchWines(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final wines = snapshot.data ?? const <Wine>[];
          final selectedWineId =
              wines.any((wine) => wine.id == _wineId) ? _wineId : null;

          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                if (selectedWineId != null) ...[
                  WineRow(wines.firstWhere((w) => w.id == selectedWineId),
                      height: 78),
                  if (!_isEditing && widget.initialBottleId != null)
                    const Text('내 셀러 · 시음 기록만 저장하고 재고는 유지합니다.', style: caption),
                  if (!_isEditing && widget.external)
                    const Text('외부 시음 · 입고 없이 기록합니다.', style: caption),
                ] else
                  const Text('와인을 불러올 수 없습니다.'),
                const SizedBox(height: 12),
                ValueListenableBuilder(
                    valueListenable: _ratingController,
                    builder: (_, v, __) => Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (int i = 1; i <= 5; i++)
                                IconButton(
                                    tooltip: '$i점',
                                    onPressed: () =>
                                        _ratingController.text = '$i',
                                    icon: PixelIcon(Glyph.star,
                                        size: 27,
                                        color:
                                            (double.tryParse(v.text) ?? 0) >= i
                                                ? burgundy
                                                : const Color(0xffd0ccc3)))
                            ])),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _memoController,
                  decoration: const InputDecoration(labelText: '메모'),
                  maxLines: 3,
                ),
                if (widget.external &&
                    !wines.any((w) => w.id == _wineId && w.isWishlisted))
                  CheckboxListTile(
                      title: const Text('위시리스트에도 담기'),
                      value: _want,
                      onChanged: (v) => setState(() => _want = v!)),
                ExpansionTile(
                    title: const Text('평점 · 날짜 · 사진 · 상세 감상'),
                    tilePadding: EdgeInsets.zero,
                    initiallyExpanded: _isEditing,
                    childrenPadding: const EdgeInsets.symmetric(vertical: 12),
                    children: [
                      TextFormField(
                        controller: _ratingController,
                        decoration: const InputDecoration(labelText: '평점'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        validator: _ratingValidator,
                      ),
                      const SizedBox(height: 12),
                      DatePickerField(
                        label: '시음일',
                        value: _tastedAt,
                        onChanged: (date) {
                          setState(() => _tastedAt = date);
                        },
                      ),
                      const SizedBox(height: 12),
                      PhotoPickerField(
                        imagePath: _selectedImagePath,
                        height: 140,
                        onImageSelected: (path) {
                          setState(() => _selectedImagePath = path);
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _pairingController,
                        decoration: const InputDecoration(labelText: '페어링 음식'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _aromaController,
                        decoration: const InputDecoration(labelText: '향'),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _palateController,
                        decoration: const InputDecoration(labelText: '맛'),
                        maxLines: 3,
                      ),
                      const SizedBox(height: 12),
                    ]),
                const SizedBox(height: 20),
                FilledButton.icon(
                  icon: _isSaving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_isEditing ? '수정 저장' : '저장'),
                  onPressed: _isSaving || selectedWineId == null ? null : _save,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() ||
        _ratingValidator(_ratingController.text) != null) {
      return;
    }

    setState(() => _isSaving = true);
    final store = MiruvorScope.of(context);
    String? importedImagePath;

    try {
      final storedImagePath = await _storedImagePath(store);
      if (_selectedImagePath != widget.initialNote?.imagePath) {
        importedImagePath = storedImagePath;
      }
      if (_isEditing) {
        await store.updateTastingNote(
          id: widget.initialNote!.id,
          wineId: widget.initialNote!.wineId,
          bottleId: widget.initialNote!.bottleId,
          acidity: widget.initialNote!.acidity,
          tannin: widget.initialNote!.tannin,
          body: widget.initialNote!.body,
          sweetness: widget.initialNote!.sweetness,
          buyAgain: widget.initialNote!.buyAgain,
          tastedAt: _tastedAt,
          rating: double.tryParse(_ratingController.text.trim()),
          pairing: _nullableText(_pairingController),
          aroma: _nullableText(_aromaController),
          palate: _nullableText(_palateController),
          memo: _nullableText(_memoController),
          imagePath: storedImagePath,
        );
      } else {
        await store.addTastingNote(
          wineId: _wineId!,
          bottleId: widget.initialBottleId,
          externalTasting: widget.external
              ? true
              : widget.initialBottleId != null
                  ? false
                  : null,
          wishlist: _want,
          tastedAt: _tastedAt,
          rating: double.tryParse(_ratingController.text.trim()),
          pairing: _nullableText(_pairingController),
          aroma: _nullableText(_aromaController),
          palate: _nullableText(_palateController),
          memo: _nullableText(_memoController),
          imagePath: storedImagePath,
        );
      }
    } catch (error) {
      await store.discardImage(importedImagePath);
      if (!mounted) {
        return;
      }

      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(error is ArgumentError
                ? error.message.toString()
                : '저장에 실패했습니다.')),
      );
      return;
    }

    if (!mounted) {
      return;
    }

    Navigator.of(context).pop();
  }

  Future<String?> _storedImagePath(MiruvorStore store) async {
    if (_selectedImagePath == null) {
      return null;
    }
    if (_selectedImagePath == widget.initialNote?.imagePath) {
      return _selectedImagePath;
    }

    return store.importImage(
      _selectedImagePath!,
      prefix: 'tasting-note',
    );
  }

  String? _ratingValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    final rating = double.tryParse(value.trim());
    if (rating == null || !rating.isFinite || rating < 0 || rating > 5) {
      return '0부터 5 사이 숫자로 입력해 주세요.';
    }
    return null;
  }

  String? _nullableText(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }
}
