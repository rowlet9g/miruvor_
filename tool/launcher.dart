// dart run tool/launcher.dart — one 24×24 pixel mark for both launchers.
import 'dart:io';
import 'dart:typed_data';

const mark = [
  '........................',
  '........................',
  '..............kkk.......',
  '.............kkk........',
  '.....kkkk...kk..........',
  '.....kllgkk.kk.kkkkk....',
  '......klggkkk.klglgk....',
  '.......kkkkkkkggggk.....',
  '.....kkk..kkkkkkkk......',
  '....khrrkkhrrkkhrrk.....',
  '....krrrkkrrrkkrrrk.....',
  '....krddkkrddkkrddk.....',
  '.....kkkkkkkkkkkkk......',
  '......khrrkkhrrk........',
  '......krrrkkrrrk...a....',
  '......krddkkrddk...a....',
  '.......kkkkkkkk..aaaaa..',
  '.........khrrk.....a....',
  '.........krrrk.....a....',
  '.........krddk..........',
  '..........kkk...........',
  '........................',
  '........................',
  '........................',
];
const palette = {
  '.': 0xfffaf9f3,
  'k': 0xff432437,
  'r': 0xff923e58,
  'd': 0xff6c283f,
  'h': 0xffefa39d,
  'l': 0xffb5b988,
  'g': 0xff7c8458,
  'a': 0xffb88345
};

void main() {
  const root = 'android/app/src/main/res';
  void render(String path, int side, {bool foreground = false}) {
    final pixels = BytesBuilder();
    final size = foreground ? 34 : 24;
    for (int y = 0; y < side; y++) {
      pixels.addByte(0);
      for (int x = 0; x < side; x++) {
        int at(int i) => ((i + .5) * size / side).floor() - (size - 24) ~/ 2;
        final row = at(y), col = at(x);
        final key =
            row < 0 || row >= 24 || col < 0 || col >= 24 ? '.' : mark[row][col];
        final rgb = palette[key]!;
        pixels.add([
          (rgb >> 16) & 255,
          (rgb >> 8) & 255,
          rgb & 255,
          if (foreground) key == '.' ? 0 : 255
        ]);
      }
    }
    final png = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
    List<int> word(int n) =>
        (ByteData(4)..setUint32(0, n)).buffer.asUint8List();
    void chunk(String tag, List<int> data) {
      int crc = 0xffffffff;
      for (final b in [...tag.codeUnits, ...data]) {
        crc ^= b;
        for (int i = 0; i < 8; i++) {
          crc = (crc >> 1) ^ ((crc & 1) == 1 ? 0xedb88320 : 0);
        }
      }
      png
        ..add(word(data.length))
        ..add(tag.codeUnits)
        ..add(data)
        ..add(word(crc ^ 0xffffffff));
    }

    chunk(
        'IHDR', [...word(side), ...word(side), 8, foreground ? 6 : 2, 0, 0, 0]);
    chunk('IDAT', zlib.encode(pixels.takeBytes()));
    chunk('IEND', []);
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(png.takeBytes());
  }

  render('assets/branding/app_icon.png', 1024);
  for (final e in {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192
  }.entries) {
    render('$root/mipmap-${e.key}/ic_launcher.png', e.value);
    render('$root/drawable-${e.key}/ic_grapes.png', e.value * 9 ~/ 4,
        foreground: true);
  }
  for (final f in Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset')
      .listSync()
      .whereType<File>()) {
    final m =
        RegExp(r'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$').firstMatch(f.path);
    if (m != null) {
      render(f.path, (double.parse(m[1]!) * int.parse(m[2]!)).round());
    }
  }
}
