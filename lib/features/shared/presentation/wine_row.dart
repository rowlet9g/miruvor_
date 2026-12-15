import 'package:flutter/material.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/utils/formatters.dart';

String won(num price) => '${formatKrw(price).replaceFirst('KRW ', '')}원';
String nameOf(Wine wine) => [
      wine.displayName,
      if (wine.vintageKind != VintageKind.unknown) wine.displayVintage
    ].join(' ');
String placeOf(Wine w) =>
    [w.type?.korean, w.country, w.region].whereType<String>().join(' · ');

class WineRow extends StatelessWidget {
  const WineRow(this.wine,
      {this.onTap, this.trailing, this.subtitle, this.height = 60, super.key});
  final Wine wine;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? subtitle;
  final double height;
  @override
  Widget build(BuildContext context) {
    final info = subtitle ?? placeOf(wine);
    return InkWell(
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Row(children: [
              SizedBox(
                  width: height * .65,
                  child:
                      Center(child: PixelBottle(wine: wine, height: height))),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(nameOf(wine),
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            height: 1.4,
                            letterSpacing: -.4)),
                    if (info.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(info, style: caption)
                    ]
                  ])),
              if (trailing != null || onTap != null) ...[
                const SizedBox(width: 10),
                trailing ?? const PixelIcon(Glyph.next, color: muted, size: 12)
              ]
            ])));
  }
}

class SheetBody extends StatelessWidget {
  const SheetBody(this.title, this.children, {super.key});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 14, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                      child:
                          Text(title, style: titleFont.copyWith(fontSize: 20))),
                  IconButton(
                      tooltip: '닫기',
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context))
                ]),
                ...children
              ])));
}
