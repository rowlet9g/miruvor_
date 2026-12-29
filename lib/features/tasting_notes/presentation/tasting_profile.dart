import 'dart:io';

import 'package:flutter/material.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/core/models/tasting_note.dart';

enum Attribute {
  acidity('산도'),
  sweetness('당도'),
  body('바디'),
  tannin('타닌');

  const Attribute(this.label);
  final String label;

  int? read(TastingNote note) => switch (this) {
        acidity => note.acidity,
        sweetness => note.sweetness,
        body => note.body,
        tannin => note.tannin,
      };
}

class _Dot extends StatelessWidget {
  const _Dot(this.filled, this.side);
  final bool filled;
  final double side;

  @override
  Widget build(BuildContext context) => Container(
        width: side,
        height: side,
        decoration: BoxDecoration(
          color: filled ? burgundy : paper,
          border: Border.all(
              color: filled ? burgundy : const Color(0xffafa99b), width: 2),
        ),
      );
}

class TastingScales extends StatelessWidget {
  const TastingScales(
      {required this.values, required this.onChanged, super.key});
  final Map<Attribute, int?> values;
  final void Function(Attribute, int?) onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('세부 평가 (선택)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 4),
          const Text('오른쪽일수록 강하고, 같은 칸을 다시 누르면 지워져요.', style: caption),
          const SizedBox(height: 4),
          for (final a in Attribute.values)
            Row(children: [
              SizedBox(
                  width: MediaQuery.textScalerOf(context).scale(16) * 2 + 16,
                  child: Text(a.label,
                      style: const TextStyle(fontWeight: FontWeight.w600))),
              for (int i = 1; i <= 5; i++)
                Expanded(
                    child: Semantics(
                  selected: values[a] == i,
                  button: true,
                  label: '${a.label} $i단계',
                  hint: values[a] == i ? '선택 해제' : null,
                  child: InkWell(
                    key: ValueKey('${a.name}-$i'),
                    onTap: () => onChanged(a, values[a] == i ? null : i),
                    child: SizedBox(
                        height: 48,
                        child: Center(child: _Dot((values[a] ?? 0) >= i, 18))),
                  ),
                )),
              SizedBox(
                  width: 24,
                  child: Text('${values[a] ?? '–'}',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: values[a] == null ? muted : burgundy))),
            ]),
        ],
      );
}

/// Shared by the journal and the wine detail screen. Multi-line text always
/// wraps inside the value column, including user-entered newlines.
class TastingProfile extends StatelessWidget {
  const TastingProfile(this.note, {super.key});
  final TastingNote note;

  @override
  Widget build(BuildContext context) {
    final labelWidth = MediaQuery.textScalerOf(context).scale(14) * 3 + 16;
    final fields = {
      '향': note.aroma,
      '맛': note.palate,
      '페어링': note.pairing,
      '총평': note.memo
    };
    final scales = Attribute.values.where((a) => a.read(note) != null);
    Widget line(String label, Widget value, {bool dots = false}) => Padding(
        padding: EdgeInsets.only(top: dots ? 6 : 10),
        child: Row(
            crossAxisAlignment:
                dots ? CrossAxisAlignment.center : CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(
                  width: labelWidth,
                  child: Text(label,
                      style: titleFont.copyWith(
                          fontSize: 14, height: 1.5, color: burgundy))),
              Expanded(child: value)
            ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final field in fields.entries)
        if (field.value?.trim().isNotEmpty ?? false)
          line(
              field.key,
              Text(field.value!,
                  style:
                      const TextStyle(color: ink, fontSize: 15, height: 1.55))),
      if (scales.isNotEmpty) ...[
        const SizedBox(height: 6),
        for (final a in scales)
          Semantics(
              label: '${a.label} ${a.read(note)}단계',
              excludeSemantics: true,
              child: line(
                  a.label,
                  Row(children: [
                    for (int i = 1; i <= 5; i++)
                      Flexible(
                          child: Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: _Dot(i <= a.read(note)!, 12))),
                  ]),
                  dots: true)),
      ],
      if (note.imagePath case final String path)
        Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Image.file(File(path),
                height: 135,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox.shrink())),
    ]);
  }
}
