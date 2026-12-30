import 'dart:typed_data';

bool isBottleImage(Uint8List bytes) {
  bool tag(int offset, List<int> value) {
    if (bytes.length < offset + value.length) return false;
    for (int i = 0; i < value.length; i++) {
      if (bytes[offset + i] != value[i]) return false;
    }
    return true;
  }

  return (tag(0, 'RIFF'.codeUnits) && tag(8, 'WEBP'.codeUnits)) ||
      tag(0, [255, 216, 255]) ||
      tag(0, [137, 80, 78, 71, 13, 10, 26, 10]);
}
