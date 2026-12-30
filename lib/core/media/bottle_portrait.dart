import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Reduce a single public, front-on packshot to the same 10×31 grid as the
/// hand-drawn bottles. Refuse wide lifestyle shots and promotional banners.
Future<Uint8List?> makePortrait(Uint8List bytes) async {
  final photo = await _decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  return photo?.full;
}

/// Managed wine photos have unique paths. Keep only the small, derived
/// swatches in memory so old records need neither migration nor a network call.
class BottlePhoto {
  const BottlePhoto(this.full, this.label);
  final Uint8List? full;
  final List<int> label;

  static final _cache = <String, Future<BottlePhoto?>>{};
  static Future<BottlePhoto?> load(String path) {
    final cached = _cache.remove(path);
    if (_cache.length >= 96) _cache.remove(_cache.keys.first);
    return _cache[path] = cached ?? _read(path);
  }

  static Future<BottlePhoto?> _read(String path) async {
    try {
      return await _decode(await ui.ImmutableBuffer.fromFilePath(path),
          local: true);
    } catch (_) {
      return null;
    }
  }
}

Future<BottlePhoto?> _decode(ui.ImmutableBuffer buffer,
    {bool local = false}) async {
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (descriptor.width * descriptor.height >
          (local ? 48000000 : 12000000)) {
        return null;
      }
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
          final src = Uint8List.sublistView(data);
          final w = frame.image.width, h = frame.image.height;
          final full = pixelate(src, w, h);
          if (full != null) return BottlePhoto(full, const []);
          if (!local || w < 16 || h < 16) return null;
          return BottlePhoto(null, labelSwatches(src, w, h));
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

/// Close-ups often omit the neck or base. Sample the centre of the label
/// instead of squeezing the entire scene into a bottle. Preserve coloured
/// ink and dark type inside each cell even when the paper is very bright.
List<int> labelSwatches(Uint8List rgba, int w, int h) {
  final side = (math.min(w, h) * .66).round();
  final left = (w - side) ~/ 2, top = (h - side) ~/ 2;
  return List.generate(8 * 9, (cell) {
    final row = cell ~/ 8, col = cell % 8;
    int count = 0, r = 0, g = 0, b = 0;
    for (int y = top + row * side ~/ 9; y < top + (row + 1) * side ~/ 9; y++) {
      for (int x = left + col * side ~/ 8;
          x < left + (col + 1) * side ~/ 8;
          x++) {
        final i = (w * y + x) * 4;
        if (rgba[i + 3] < 128) continue;
        final red = rgba[i], green = rgba[i + 1], blue = rgba[i + 2];
        final low = math.min(red, math.min(green, blue));
        final high = math.max(red, math.max(green, blue));
        final weight = 1 + (high - low) ~/ 36 + (high < 108 ? 2 : 0);
        r += red * weight;
        g += green * weight;
        b += blue * weight;
        count += weight;
      }
    }
    if (count == 0) return 0xfff4eace;
    int tone(int sum) =>
        (((sum / count - 128) * 1.17 + 128) / 32).round().clamp(1, 8) * 31;
    return 0xff000000 | (tone(r) << 16) | (tone(g) << 8) | tone(b);
  });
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
  int radius = 2;
  for (int y = 0; y < 31; y++) {
    int l = 10, r = -1;
    for (int x = 0; x < 10; x++) {
      int count = 0, body = 0, red = 0, green = 0, blue = 0, total = 0;
      // Keep the top of the foil visible below the one-pixel outline.
      for (int a = y == 1 ? minY : minY + y * height ~/ 31;
          a < minY + (y + 1) * height ~/ 31;
          a++) {
        for (int b = minX + x * width ~/ 10;
            b < minX + (x + 1) * width ~/ 10;
            b++) {
          final i = (a * w + b) * 4;
          count++;
          if (opaque(i)) body++;
          if (src[i + 3] < 128) continue;
          final high = math.max(src[i], math.max(src[i + 1], src[i + 2]));
          final low = math.min(src[i], math.min(src[i + 1], src[i + 2]));
          // Small patches of vivid print otherwise disappear into pale paper.
          final weight = 1 + (high - low) ~/ 22 + (high < 95 ? 2 : 0);
          red += src[i] * weight;
          green += src[i + 1] * weight;
          blue += src[i + 2] * weight;
          total += weight;
        }
      }
      final p = (y * 10 + x) * 4;
      int tone(int v) =>
          total == 0 ? 240 : ((v / total) / 32).round().clamp(1, 8) * 31;
      out[p] = tone(red);
      out[p + 1] = tone(green);
      out[p + 2] = tone(blue);
      if (count > 0 && body / count > .22) {
        l = math.min(l, x);
        r = x;
      }
    }
    // A pale neck can blend into a white background on one side. Keep the
    // silhouette continuous across the shoulders and the label.
    final extent = ((r - l + 1) / 2).round().clamp(2, 5);
    radius = y == 30
        ? 4
        : math.max(
            radius, math.max(y >= 12 ? 5 : 2, math.min(radius + 1, extent)));
    l = 5 - radius;
    r = 4 + radius;
    for (int x = l; x <= r; x++) {
      final i = (y * 10 + x) * 4;
      if (x == l || x == r || y == 0 || y == 30) {
        out[i] = 48;
        out[i + 1] = 38;
        out[i + 2] = 43;
      } else if (x == r - 1) {
        for (int c = 0; c < 3; c++) {
          out[i + c] = out[i + c] * 8 ~/ 10;
        }
      }
      out[i + 3] = 255;
    }
  }
  return out;
}
