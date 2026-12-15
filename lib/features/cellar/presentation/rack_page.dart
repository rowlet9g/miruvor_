import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/core/database/app_database.dart';
import 'package:miruvor/core/models/bottle.dart';
import 'package:miruvor/core/models/cellar_grid.dart';
import 'package:miruvor/core/models/wine_type.dart';
import 'package:miruvor/core/store/miruvor_scope.dart';
import 'package:miruvor/features/cellar/presentation/cellar_inventory_page.dart';
import 'package:miruvor/features/cellar/presentation/wine_detail_page.dart';
import 'package:miruvor/features/cellar/presentation/wine_flow.dart';
import 'package:miruvor/features/shared/presentation/wine_row.dart';
import 'package:miruvor/features/tasting_notes/presentation/tasting_notes_page.dart';

class RackPage extends StatefulWidget {
  const RackPage({this.focusId, super.key});
  final String? focusId;
  @override
  State<RackPage> createState() => _RackPageState();
}

class _RackPageState extends State<RackPage> {
  String? _selected;
  WineType? _type;
  int _page = 0;
  bool _moving = false;
  String? _pending;
  late Stream<List<WineWithBottle>> _stream;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream = MiruvorScope.of(context).watchCellar();
  }

  @override
  void didUpdateWidget(RackPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusId != widget.focusId) _pending = widget.focusId;
  }

  void _message(String s) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(s),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 84)));
  }

  Future<void> _receive([int? slot]) async {
    final wine = await chooseWine(context, WineUse.intake);
    if (wine == null || !mounted) return;
    final id = await receiveWine(context, wine, slot: slot);
    if (id != null && mounted) setState(() => _pending = id);
  }

  Future<void> _move(String id, int? newSlot) async {
    if (newSlot == null) {
      _message('세로로 이어진 빈칸 두 개가 필요합니다.');
      return;
    }
    try {
      await MiruvorScope.of(context).moveBottle(id, newSlot);
      if (mounted) {
        setState(() {
          _selected = id;
          _moving = false;
        });
      }
    } catch (_) {
      if (mounted) _message('빈칸 두 개를 다시 선택해 주세요.');
    }
  }

  Future<void> _manage(WineWithBottle item) async {
    final action = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) {
          Widget option(String label, String id) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(label),
              onTap: () => Navigator.pop(ctx, id));
          return SheetBody('병 관리', [
            WineRow(item.wine, subtitle: _description(item)),
            const Divider(),
            option('보관 위치·병 정보 수정', 'edit'),
            option('격자 이동', 'move'),
            option('와인 상세', 'detail'),
            option('같은 와인 입고', 'more'),
            option('선물함', 'gift'),
            option('반품함', 'returnBottle'),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, 'consume'),
                child: const Text('다 마심'))
          ]);
        });
    if (action == null || !mounted) return;
    switch (action) {
      case 'move':
        setState(() {
          _selected = item.bottle.id;
          _moving = true;
        });
      case 'detail':
        _detail(item);
      case 'more':
        final id = await receiveWine(context, item.wine);
        if (id != null && mounted) setState(() => _pending = id);
      default:
        await actOnBottle(
            context, item.wine, item.bottle, StockAction.values.byName(action));
    }
  }

  void _detail(WineWithBottle item) => Navigator.push<void>(context,
      MaterialPageRoute(builder: (_) => WineDetailPage(wine: item.wine)));
  String _description(WineWithBottle item) {
    final b = item.bottle;
    return [
      b.storageLocation ?? '위치 미지정',
      switch (b.acquisitionKind) {
        AcquisitionKind.purchase => item.purchasePrice == null
            ? '구매 · 가격 미상'
            : '구매 ${won(item.purchasePrice!)}',
        AcquisitionKind.gift => '선물',
        AcquisitionKind.other => '기타',
        _ => '취득 경로 미상'
      },
      if (b.volumeMl != null) '${b.volumeMl} mL'
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<WineWithBottle>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('보유 와인을 불러오지 못했습니다.'));
        }
        if (snap.data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snap.data!
            .where((e) => e.bottle.isInStock && e.bottle.cellarSlot != null)
            .toList()
          ..sort(
              (a, b) => a.bottle.cellarSlot!.compareTo(b.bottle.cellarSlot!));
        int pageOf(WineWithBottle e) => CellarGrid.page(e.bottle.cellarSlot!);
        final pages = all.isEmpty ? 1 : pageOf(all.last) + 1;
        final requested = all.where((e) => e.bottle.id == _pending).firstOrNull;
        if (requested != null) {
          _type = null;
          _page = pageOf(requested);
          _selected = _pending;
          _pending = null;
          _moving = false;
        }
        _page = math.min(_page, pages - 1);
        final kinds = all.map((e) => e.wine.type).whereType<WineType>().toSet();
        if (!kinds.contains(_type)) _type = null;
        bool matches(WineWithBottle e) => _type == null || e.wine.type == _type;
        final filtered = all.where(matches);
        final region = all.where((e) => pageOf(e) == _page).toList();
        final active = region.where(matches);
        final selected =
            active.where((e) => e.bottle.id == _selected).firstOrNull ??
                active.firstOrNull;
        if (_moving && selected?.bottle.id != _selected) _moving = false;
        final offset = _page * CellarGrid.cells;
        final grid = CellarGrid(region
            .where((e) => !_moving || selected != e)
            .map((e) => e.bottle.cellarSlot!));
        return LayoutBuilder(builder: (context, box) {
          final side = math.min(box.maxWidth - 40,
              math.min(420.0, math.max(244.0, box.maxHeight - 245)));
          return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: ConstrainedBox(
                  constraints: BoxConstraints(
                      minHeight: math.max(0, box.maxHeight - 22)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_moving)
                                Row(children: [
                                  const Expanded(child: Text('옮길 빈칸을 선택하세요')),
                                  TextButton(
                                      onPressed: () =>
                                          setState(() => _moving = false),
                                      child: const Text('취소'))
                                ])
                              else
                                Row(children: [
                                  PopupMenuButton<WineType?>(
                                      tooltip: '종류별 보기',
                                      itemBuilder: (ctx) => [
                                            PopupMenuItem<WineType?>(
                                                onTap: () => setState(
                                                    () => _type = null),
                                                child: const Text('전체')),
                                            for (final k in kinds)
                                              PopupMenuItem<WineType?>(
                                                  value: k,
                                                  child: Text(k.korean))
                                          ],
                                      onSelected: (v) => setState(() {
                                            _type = v;
                                            _page =
                                                pageOf(all.firstWhere(matches));
                                          }),
                                      child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 12),
                                          child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(_type?.korean ?? '전체',
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 15)),
                                                const SizedBox(width: 6),
                                                const PixelIcon(Glyph.down,
                                                    size: 7, color: muted)
                                              ]))),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: TextButton(
                                              key: const ValueKey('stock-list'),
                                              style: TextButton.styleFrom(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 3)),
                                              onPressed: () => Navigator.push<void>(
                                                  context,
                                                  MaterialPageRoute(
                                                      builder: (_) => Scaffold(
                                                          appBar: AppBar(
                                                              title: const Text(
                                                                  '보유 목록')),
                                                          body:
                                                              const CellarInventoryPage()))),
                                              child: Tooltip(
                                                  message: '보유 목록과 원가',
                                                  child: Text('${filtered.map((e) => e.wine.id).toSet().length}종 · ${filtered.length}병', style: caption))))),
                                  Tooltip(
                                      message: '입고',
                                      child: FilledButton.icon(
                                          onPressed: () => _receive(),
                                          icon: const PixelIcon(Glyph.plus,
                                              size: 13, color: paper),
                                          label: const Text('입고'),
                                          style: FilledButton.styleFrom(
                                              minimumSize: const Size(72, 42))))
                                ]),
                              const SizedBox(height: 10),
                              Center(
                                  child: SizedBox.square(
                                      dimension: side,
                                      child: _Board(
                                          offset: offset,
                                          items: region,
                                          selected: selected,
                                          filter: _type,
                                          moving: _moving,
                                          onMove: _move,
                                          onSelect: (e) {
                                            if (!_moving) {
                                              setState(() =>
                                                  _selected = e.bottle.id);
                                            }
                                          },
                                          onSpace: (s) {
                                            final target = grid.at(s);
                                            if (_moving && selected != null) {
                                              _move(selected.bottle.id, target);
                                            } else if (target != null) {
                                              _receive(target);
                                            } else {
                                              _message(
                                                  '세로로 이어진 빈칸 두 개가 필요합니다.');
                                            }
                                          }))),
                              if (pages > 1)
                                Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      IconButton(
                                          tooltip: '이전 페이지',
                                          onPressed: _page == 0 || _moving
                                              ? null
                                              : () => setState(() => _page--),
                                          icon: const Icon(Icons.chevron_left)),
                                      Text('${_page + 1} / $pages',
                                          style: caption),
                                      IconButton(
                                          tooltip: '다음 페이지',
                                          onPressed: _page >= pages - 1 ||
                                                  _moving
                                              ? null
                                              : () => setState(() => _page++),
                                          icon: const Icon(Icons.chevron_right))
                                    ]),
                              const SizedBox(height: 18),
                              if (selected == null)
                                Text(
                                    all.isEmpty
                                        ? '입고를 누르거나 빈칸을 골라 첫 병을 넣어 보세요.'
                                        : '이 페이지에 조건에 맞는 병이 없습니다.',
                                    style: caption)
                              else
                                InkWell(
                                    onTap: () => _detail(selected),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(nameOf(selected.wine),
                                              style: subheading),
                                          if (placeOf(selected.wine)
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(placeOf(selected.wine),
                                                style: caption)
                                          ],
                                          const SizedBox(height: 10),
                                          Text(_description(selected),
                                              style:
                                                  caption.copyWith(color: ink))
                                        ])),
                              const SizedBox(height: 16),
                            ]),
                        if (selected != null && !_moving)
                          Row(children: [
                            Expanded(
                                child: OutlinedButton(
                                    onPressed: () => _manage(selected),
                                    child: const Text('병 관리'))),
                            const SizedBox(width: 10),
                            Expanded(
                                child: FilledButton(
                                    onPressed: () => Navigator.push<void>(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) => AddTastingNotePage(
                                                initialWineId: selected.wine.id,
                                                initialBottleId:
                                                    selected.bottle.id))),
                                    child: const Text('시음 기록')))
                          ])
                      ])));
        });
      });
}

class _Board extends StatefulWidget {
  const _Board(
      {required this.offset,
      required this.items,
      required this.selected,
      required this.filter,
      required this.moving,
      required this.onMove,
      required this.onSelect,
      required this.onSpace});
  final int offset;
  final List<WineWithBottle> items;
  final WineWithBottle? selected;
  final WineType? filter;
  final bool moving;
  final void Function(String, int?) onMove;
  final ValueChanged<WineWithBottle> onSelect;
  final ValueChanged<int> onSpace;
  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  String? dragging;
  Offset delta = Offset.zero;
  void clear() => setState(() {
        dragging = null;
        delta = Offset.zero;
      });
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (ctx, box) {
        const n = CellarGrid.side;
        final d = (box.maxWidth - 2) / n;
        final cells = <int>{
          for (final e in widget.items) ...[
            e.bottle.cellarSlot!,
            e.bottle.cellarSlot! + n
          ]
        };
        final grid = CellarGrid(widget.items
            .where((e) => e.bottle.id != dragging)
            .map((e) => e.bottle.cellarSlot!));
        int? destination(int slot) {
          final x = slot % n + (delta.dx / d).round();
          final y = (slot - widget.offset) ~/ n + (delta.dy / d).round();
          if (x < 0 || x >= n || y < 0 || y >= n - 1) return null;
          return widget.offset + y * n + x;
        }

        Widget position(int index, Widget child,
                {int height = 1,
                Offset move = Offset.zero,
                bool ghost = false}) =>
            Positioned(
                key: ValueKey('cell-$index-$height-$ghost'),
                left: 2 + index % n * d + move.dx,
                top: 2 + (index - widget.offset) ~/ n * d + move.dy,
                width: d - 2,
                height: d * height - 2,
                child: child);
        const shadow = [
          BoxShadow(color: Color(0xffe4e0d6), offset: Offset(1.5, 1.5))
        ];
        final pieces = [...widget.items];
        if (dragging != null) {
          pieces.sort((a, b) =>
              (a.bottle.id == dragging ? 1 : 0) -
              (b.bottle.id == dragging ? 1 : 0));
        }
        return ColoredBox(
            color: const Color(0xffc9c5b9),
            child: Stack(clipBehavior: Clip.none, children: [
              for (int i = widget.offset;
                  i < widget.offset + CellarGrid.cells;
                  i++)
                position(
                    i,
                    DecoratedBox(
                        decoration:
                            const BoxDecoration(color: Color(0xffdfddd2)),
                        child: Padding(
                            padding: const EdgeInsets.only(top: 1.5, left: 1.5),
                            child: ColoredBox(
                                color: const Color(0xfff1efe7),
                                child: cells.contains(i)
                                    ? null
                                    : Semantics(
                                        button: true,
                                        label:
                                            '${widget.moving ? '병 놓기' : '입고'} ${(i - widget.offset) ~/ n + 1}행 ${i % n + 1}열',
                                        child: GestureDetector(
                                            key: ValueKey('empty-$i'),
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () =>
                                                widget.onSpace(i))))))),
              for (final e in pieces) ...[
                if (e.bottle.id == dragging)
                  if (destination(e.bottle.cellarSlot!) case final int dest)
                    position(
                        dest,
                        ColoredBox(
                            color: grid.free(dest)
                                ? const Color(0xffcadbc1)
                                : const Color(0xffe6b7bd)),
                        height: 2,
                        ghost: true),
                position(
                    e.bottle.cellarSlot!,
                    KeyedSubtree(
                        key: ValueKey(e.bottle.id),
                        child: Builder(builder: (context) {
                          final b = e.bottle, id = b.id, slot = b.cellarSlot!;
                          final enabled = widget.filter == null ||
                              e.wine.type == widget.filter;
                          final selected = widget.selected == e;
                          final lift = id == dragging;
                          return Semantics(
                              button: true,
                              selected: selected,
                              enabled: enabled,
                              label:
                                  '${nameOf(e.wine)} · ${b.storageLocation ?? '위치 미지정'} · ${(slot - widget.offset) ~/ n + 1}행 ${slot % n + 1}열',
                              child: GestureDetector(
                                  key: ValueKey('slot-$id'),
                                  dragStartBehavior: DragStartBehavior.down,
                                  behavior: HitTestBehavior.opaque,
                                  onTap:
                                      enabled ? () => widget.onSelect(e) : null,
                                  onPanStart: !enabled || widget.moving
                                      ? null
                                      : (_) => setState(() => dragging = id),
                                  onPanUpdate: !enabled || widget.moving
                                      ? null
                                      : (details) => setState(
                                          () => delta += details.delta),
                                  onPanEnd: !enabled || widget.moving
                                      ? null
                                      : (_) {
                                          final target = destination(slot);
                                          clear();
                                          if (target != slot) {
                                            widget.onMove(
                                                id,
                                                target != null &&
                                                        grid.free(target)
                                                    ? target
                                                    : null);
                                          }
                                        },
                                  onPanCancel: clear,
                                  child: DecoratedBox(
                                      decoration: BoxDecoration(
                                          color: lift
                                              ? Colors.transparent
                                              : selected
                                                  ? const Color(0xffefdede)
                                                  : const Color(0xfff7f5ed),
                                          boxShadow: lift
                                              ? null
                                              : selected
                                                  ? const [
                                                      BoxShadow(
                                                          color: burgundy,
                                                          spreadRadius: 2)
                                                    ]
                                                  : shadow,
                                          border: selected && !lift
                                              ? Border.all(color: burgundy)
                                              : null),
                                      child: Center(
                                          child: Opacity(
                                              opacity: enabled ? 1 : .16,
                                              child: PixelBottle(
                                                  wine: e.wine,
                                                  height: d * 1.63))))));
                        })),
                    height: 2,
                    move: e.bottle.id == dragging ? delta : Offset.zero)
              ]
            ]));
      });
}
