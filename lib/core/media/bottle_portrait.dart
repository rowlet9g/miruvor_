import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Reduce a single public, front-on packshot to the same 10×31 grid as the
/// hand-drawn bottles. Refuse wide lifestyle shots and promotional banners.
Future<Uint8List?> makePortrait(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (descriptor.width * descriptor.height > 12000000) return null;
      final scale =
          math.min(1, 360 / math.max(descriptor.width, descriptor.height));
      final codec = await descriptor.instantiateCodec(
          targetWidth: (descriptor.width * scale).round().clamp(1, 360),
          targetHeight: (descriptor.height * scale).round().clamp(1, 360));
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image
              .toByteData(format: ui.ImageByteFormat.rawStraightRgba);
          if (data == null) return null;
          return pixelate(Uint8List.sublistView(data), frame.image.width,
              frame.image.height);
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

Uint8List? pixelate(Uint8List src, int w, int h) {
  int minX = w, minY = h, maxX = -1, maxY = -1;
  bool opaque(int i) =>
      src[i + 3] > 128 &&
      (src[i] < 230 || src[i + 1] < 230 || src[i + 2] < 230);
  for (int y = 0; y < h; y++) {
    int l = w, r = -1;
    for (int x = 0; x < w; x++) {
      if (opaque(4 * (y * w + x))) {
        l = math.min(l, x);
        r = x;
      }
    }
    if (r - l < 2) continue;
    minX = math.min(minX, l);
    maxX = math.max(maxX, r);
    minY = math.min(minY, y);
    maxY = y;
  }
  final width = maxX - minX + 1, height = maxY - minY + 1;
  if (height < 31 ||
      width < 8 ||
      width / height < .12 ||
      width / height > .52) {
    return null;
  }
  final out = Uint8List(10 * 31 * 4);
  for (int y = 0; y < 31; y++) {
    int l = 10, r = -1;
    for (int x = 0; x < 10; x++) {
      int count = 0, body = 0, red = 0, green = 0, blue = 0;
      for (int a = minY + y * height ~/ 31;
          a < minY + (y + 1) * height ~/ 31;
          a++) {
        for (int b = minX + x * width ~/ 10;
            b < minX + (x + 1) * width ~/ 10;
            b++) {
          final i = (a * w + b) * 4;
          count++;
          if (opaque(i)) body++;
          red += src[i];
          green += src[i + 1];
          blue += src[i + 2];
        }
      }
      final p = (y * 10 + x) * 4;
      int tone(int v) => (v / math.max(count, 1) / 36).round() * 36;
      out[p] = tone(red);
      out[p + 1] = tone(green);
      out[p + 2] = tone(blue);
      if (count > 0 && body / count > .22) {
        l = math.min(l, x);
        r = x;
      }
    }
    if (y >= 12 && y < 30 && r - l < 4) {
      l = 1;
      r = 8;
    }
    if (r < l) {
      l = 4;
      r = 5;
    }
    for (int x = l; x <= r; x++) {
      final i = (y * 10 + x) * 4;
      if (x == l || x == r || y == 0 || y == 30) {
        out[i] = 48;
        out[i + 1] = 38;
        out[i + 2] = 43;
      }
      out[i + 3] = 255;
    }
  }
  return out;
}
