import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/core/media/bottle_portrait.dart';
import 'package:miruvor/core/models/wine.dart';
import 'package:miruvor/core/models/wine_type.dart';

enum Glyph {
  find(
      '..######...../.##....##..../##......##.../#........#.../#........#.../#........#.../#........#.../##......##.../.##....###.../..######.##../..........##./...........##/............#'),
  bottles(
      '..###........./..#.#........./..###....###../..#.#....#.#../..#.#....###../.#...#...#.#../#.....#..#.#../#.....#.#...#./#######.#...#./#.....#.#####./#.....#.#...#./#######.#####./#.....#.#...#./#######.#####.'),
  deal(
      '......######./.....##....#./....##.....#./...##...##.#./..##....##.#./.##........#./##........##./#........##../.#......##.../..#....##..../...#..##...../....###....../.............'),
  journal(
      '.###########./##.........#./#..#.......#./#..#.####..#./#..#.......#./#..#.###...#./#..#.......#./#..#.......#./#..#.......#./##########.#./#.........#../############./.............'),
  gear(
      '.....###...../..#..#.#..#../.####...####./..#.......#../..#..###..#../##..#...#..##/#...#...#...#/##..#...#..##/..#..###..#../..#.......#../.####...####./..#..#.#..#../.....###.....'),
  plus('...#.../...#.../...#.../#######/...#.../...#.../...#...'),
  down('#.....#/.#...#./..#.#../...#...'),
  next('#.../.#../..#./...#/..#./.#../#...'),
  lens(
      '....#####..../...#.....#.../.##.......##./#...........#/#....###....#/#...#...#...#/#...#...#...#/#...#...#...#/#....###....#/#...........#/.###########.'),
  album(
      '#############/#...........#/#.......##..#/#.......##..#/#...........#/#..##.......#/#.#..#...#..#/##....#.#.#.#/#......#...##/#...........#/#############'),
  star(
      '....#..../....#..../...###.../#########/.#######./..#####../..#####../..##.##../.#.....#.'),
  shine('..#../..#../#####/..#../..#..');

  const Glyph(this.pattern);
  final String pattern;
}

class PixelIcon extends StatelessWidget {
  const PixelIcon(this.glyph, {this.size = 22, this.color, super.key});
  final Glyph glyph;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final rows = glyph.pattern.split('/');
    final tone = color ?? IconTheme.of(context).color ?? ink;
    return CustomPaint(
        size: Size(size * rows.first.length / rows.length, size),
        painter: _Sprite(rows, {'#': tone}, null));
  }
}

class _Sprite extends CustomPainter {
  _Sprite(this.rows, this.tones, this.rgba);
  final List<String> rows;
  final Map<String, Color> tones;
  final Uint8List? rgba;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    final dx = size.width / rows.first.length, dy = size.height / rows.length;
    final data = rgba;
    for (int y = 0; y < rows.length; y++) {
      for (int x = 0; x < rows[y].length; x++) {
        final offset = 4 * (y * 10 + x);
        final c = data == null
            ? tones[rows[y][x]]
            : Color.fromARGB(data[offset + 3], data[offset], data[offset + 1],
                data[offset + 2]);
        if (c == null || c.a == 0) continue;
        canvas.drawRect(
            Rect.fromLTRB(x * dx, y * dy, (x + 1) * dx, (y + 1) * dy),
            paint..color = c);
      }
    }
  }

  @override
  bool shouldRepaint(_Sprite old) =>
      old.rows != rows || old.tones != tones || old.rgba != rgba;
}

class PixelBottle extends StatelessWidget {
  const PixelBottle({this.wine, this.height = 62, this.pixels, super.key});
  final Wine? wine;
  final double height;
  final Uint8List? pixels;
  static const palettes = [
    'd2cfc4 908b85 fff9d8 e7dd97 c1b56d 968847 fff9e2 e0d9bf 799348',
    'af5354 742d43 ae7975 622e43 472234 341b2d f5e1ba d5b991 a64b47',
    'f3d2bc c08472 ffebcc eaa38a cb7767 a15b55 fae2d3 e8b599 c05662',
    'e7b966 97703b 809479 455f4b 2c4538 23362e 2f4e43 d6af66 e8c581',
    'bf9956 85623c eff0b3 a9ad65 767545 505332 ffedc8 dac98e 76503c',
    'a75170 722e50 a67584 5a3245 3c2739 312133 784155 bd8855 edc581',
    'a34647 722d43 9c7170 532f3f 402335 311c29 f5dfbf d4b187 884353',
    'e7ce93 986d42 98a482 465948 33433b 203327 f9e6bd cb9b59 806542'
  ];
  static const motifs = [
    'rrcccccc/rcrcccmc/crrcccmc/rrccccmc/ccrcccmc/rrcccccc/rccccccc',
    'cccccccc/cccrrccc/ccrrrrcc/cccrrccc/cccccccc/crrrrrrc/cccccccc',
    'cccccccc/cccrcccc/ccrrrccc/cccrrccc/cccrcccc/ccrccrcc/cccccccc',
    'rrrrrrrr/cccccccc/cccrrccc/ccrrrrcc/cccrrccc/cccccccc/rrrrrrrr',
    'cccccccc/ccccrccc/cccrrrcc/crrrrrrc/cccccccc/crrrrrrc/cccccccc',
    'rrrrrrrr/crccccrc/crcrrcrc/cccrrccc/cccccccc/cccrrccc/rrrrrrrr',
    'rrrrrrrr/cccccccc/ccrrrrcc/cccrrccc/cccccccc/crrrrrrc/rrrrrrrr',
    'rrrrrrrr/cccccccc/cccrrccc/ccrrrrcc/cccccccc/ccrrrrcc/rrrrrrrr'
  ];
  static _Sprite _template(
      int id, Uint8List? data, int variant, List<int>? label) {
    final shades = palettes[id].split(' ');
    final colors = <String, Color>{
      for (int i = 0; i < shades.length; i++)
        'abhgsdcur'[i]: Color(int.parse('ff${shades[i]}', radix: 16)),
      'm': const Color(0xff40313a),
      'k': const Color(0xff30262b),
      'w': const Color(0xfffff5de)
    };
    // Keep the scanner emblem fixed. Unpictured wines vary independently
    // in capsule, shoulder, label pattern and ink, even within one style.
    final custom = variant != 0;
    final bubbly = id == 3 || id == 7,
        slope = id == 2 || bubbly || (variant & 8) != 0,
        metal = id == 0 && (variant & 16) == 0;
    if (custom) {
      const foils = [
        0xffc29a52,
        0xff842d48,
        0xff355748,
        0xffb9afa5,
        0xff3b3540,
        0xffc05739,
        0xff61638c
      ];
      final foil = Color(foils[(variant >> 5) % foils.length]);
      colors['a'] = foil;
      colors['b'] = Color.lerp(foil, colors['k'], .38)!;
      final darkPaper = id == 3 || id == 5;
      colors['r'] = darkPaper
          ? Color.lerp(foil, colors['w'], .6)!
          : Color.lerp(foil, colors['k'], .22)!;
    }
    final rows = [
      '...kkkk...',
      '...kabk...',
      metal ? '...kwwk...' : '...kaak...',
      '...kabk...',
      '...kabk...',
      '...kbak...',
      metal ? '...kkbk...' : '...kabk...',
      bubbly ? '...kaak...' : '...kgsk...',
      bubbly ? '...kabk...' : '...kgsk...',
      if (slope) ...[
        bubbly ? '..kwaabk..' : '..khggsk..',
        bubbly ? '..kabbak..' : '..khggsk..',
        bubbly ? '.kwaabbbk.' : '.khgggssk.',
        bubbly ? '.kbsabssk.' : '.khgggssk.'
      ] else ...[
        '..khggsk..',
        '.khgggssk.'
      ],
      'kghgggssdk',
      'khgggggsdk'
    ];
    while (rows.length < (bubbly ? 18 : (id == 0 ? 15 : 16))) {
      rows.add('khgggggsdk');
    }
    if (label != null && label.length == 72) {
      for (int y = 0; y < 9; y++) {
        final cells = StringBuffer('k');
        for (int x = 0; x < 8; x++) {
          final index = y * 8 + x;
          final key = String.fromCharCode(0x100 + index);
          final shade = Color(label[index]);
          colors[key] =
              x == 0 || x == 7 ? Color.lerp(shade, colors['k'], .22)! : shade;
          cells.write(key);
        }
        rows.add('${cells}k');
      }
    } else {
      rows.addAll([
        'kuccccccuk',
        ...motifs[custom ? (variant >> 10) % motifs.length : id]
            .split('/')
            .map((v) => 'k${v}k'),
        'kuuuuuuuuk'
      ]);
    }
    while (rows.length < 28) {
      rows.add('khgggggsdk');
    }
    rows.addAll(['ksggggssdk', 'kdssddssdk', '.kkkkkkkk.']);
    return _Sprite(rows, colors, data?.length == 1240 ? data : null);
  }

  @override
  Widget build(BuildContext context) {
    final identity = [wine?.producer, wine?.name]
        .whereType<String>()
        .join('|')
        .toLowerCase();
    final variant = identity.isEmpty
        ? 0
        : identity.runes.fold<int>(5381, (v, i) => (v * 33 ^ i) & 0x7fffffff);
    final id = switch (wine?.type) {
      WineType.red => [1, 5, 6][variant % 3],
      WineType.white => variant.isEven ? 0 : 4,
      WineType.rose => 2,
      WineType.sparkling => variant.isEven ? 3 : 7,
      WineType.fortified => 5,
      WineType.dessert => 4,
      _ => wine == null ? 0 : 6
    };
    final portrait = pixels ?? wine?.displayPortrait;
    final path = wine?.imagePath;
    Widget paint(BottlePhoto? photo) => CustomPaint(
        painter: _template(id, portrait ?? photo?.full, variant, photo?.label));
    return SizedBox(
        width: height * 10 / 31,
        height: height,
        child: portrait != null || path == null || path.isEmpty
            ? paint(null)
            : FutureBuilder<BottlePhoto?>(
                key: ValueKey(path),
                future: BottlePhoto.load(path),
                builder: (_, snapshot) => paint(snapshot.data)));
  }
}

class ScannerArt extends StatelessWidget {
  const ScannerArt({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox(
      width: 122,
      height: 108,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: CustomPaint(painter: _Corners())),
        PixelBottle(height: 93),
        Positioned(
            right: 22,
            top: 18,
            child: PixelIcon(Glyph.shine, size: 15, color: burgundy)),
        Positioned(
            right: 14,
            top: 37,
            child: PixelIcon(Glyph.shine, size: 7, color: burgundy))
      ]));
}

class _Corners extends CustomPainter {
  const _Corners();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xffaba497);
    for (final x in [0.0, size.width]) {
      for (final y in [0.0, size.height]) {
        canvas.save();
        canvas.translate(x, y);
        canvas.scale(x == 0 ? 1.0 : -1.0, y == 0 ? 1.0 : -1.0);
        canvas.drawRect(const Rect.fromLTWH(0, 0, 18, 3), paint);
        canvas.drawRect(const Rect.fromLTWH(0, 0, 3, 18), paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Corners old) => false;
}
