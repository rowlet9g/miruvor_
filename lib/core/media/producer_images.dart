import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:html/parser.dart' as html;
import 'package:miruvor/core/media/image_format.dart';
import 'package:miruvor/core/media/bottle_portrait.dart';

typedef PortraitOption = ({Uint8List image, Uint8List pixels, String host});

bool _publicSite(Uri u) =>
    u.scheme == 'https' &&
    u.port == 443 &&
    u.userInfo.isEmpty &&
    u.host.contains('.') &&
    u.host.length <= 253 &&
    RegExp(r'^[a-z0-9.-]+$').hasMatch(u.host) &&
    !u.host.endsWith('.local') &&
    !u.host.endsWith('.localhost') &&
    InternetAddress.tryParse(u.host) == null &&
    u.toString().length <= 4096;

// Only open connections to public addresses. Pin the approved address while
// retaining the original hostname for TLS verification, including redirects.
bool publicImageAddress(InternetAddress address) {
  final b = address.rawAddress;
  if (b.length == 16) {
    return b[0] & 0xe0 == 0x20 &&
        !(b[0] == 0x20 &&
            (b[1] == 2 ||
                (b[1] == 1 && (b[2] < 2 || (b[2] == 13 && b[3] == 184)))));
  }
  final a = b[0], s = b[1];
  return a > 0 &&
      a < 224 &&
      a != 10 &&
      a != 127 &&
      !(a == 100 && s >= 64 && s <= 127) &&
      !(a == 169 && s == 254) &&
      !(a == 172 && s >= 16 && s <= 31) &&
      !(a == 192 && (s == 168 || s == 0 || s == 88)) &&
      !(a == 198 && (s == 18 || s == 19 || (s == 51 && b[2] == 100))) &&
      !(a == 203 && s == 0 && b[2] == 113);
}

List<Uri> pictureLinks(Uri page, String markup) {
  final doc = html.parse(markup);
  final result = <Uri>{};
  void add(Object? raw) {
    if (result.length >= 8 ||
        raw is! String ||
        raw.trim().isEmpty ||
        raw.length > 4096) {
      return;
    }
    try {
      final uri = page.resolve(raw.trim()).removeFragment();
      if (_publicSite(uri) &&
          uri != page &&
          !RegExp(r'\.(svg|gif|ico|pdf|mp4)$', caseSensitive: false)
              .hasMatch(uri.path)) {
        result.add(uri);
      }
    } on FormatException {/* Ignore malformed markup. */}
  }

  for (final meta in doc.querySelectorAll(
      'meta[property="og:image"],meta[property="og:image:secure_url"],meta[name="twitter:image"],link[rel="image_src"]')) {
    add(meta.attributes['content'] ?? meta.attributes['href']);
  }
  void images(Object? node) {
    if (node is List) {
      for (final value in node) {
        images(value);
      }
    } else if (node is Map) {
      add(node['contentUrl'] ?? node['url']);
    } else {
      add(node);
    }
  }

  for (final script
      in doc.querySelectorAll('script[type="application/ld+json"]')) {
    try {
      final data = jsonDecode(script.text);
      final entries = data is List
          ? data
          : [
              data,
              if (data is Map && data['@graph'] is List) ...data['@graph']
            ];
      for (final obj in entries.whereType<Map>()) {
        if (obj['@type'] == 'Product') images(obj['image']);
      }
    } on FormatException {
      continue;
    }
  }
  for (final region
      in doc.querySelectorAll('header,footer,nav,.related,.upsells')) {
    region.remove();
  }
  for (final img in doc.querySelectorAll('img')) {
    final a = img.attributes;
    final width = int.tryParse(a['width'] ?? '');
    if (width != null && width < 72) continue;
    final src = a['data-large_image'] ??
        a['data-src'] ??
        a['data-lazy-src'] ??
        a['src'] ??
        a['srcset']?.split(' ').first;
    if (src == null ||
        RegExp(r'logo|favicon|placeholder|sprite|/icons/', caseSensitive: false)
            .hasMatch(src)) {
      continue;
    }
    add(src);
  }
  return result.toList();
}

class ProducerImages {
  // No cookies, API key, wine data or local photo is sent.
  final _client = HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 6)
    ..connectionFactory = (uri, _, __) async {
      final ips = await InternetAddress.lookup(uri.host);
      final ip = ips.firstWhere(publicImageAddress,
          orElse: () => throw const FormatException());
      final task = await Socket.startConnect(ip, uri.port);
      // The custom factory is responsible for the HTTPS handshake.
      final tls = task.socket
          .then((socket) => SecureSocket.secure(socket, host: uri.host));
      return ConnectionTask.fromSocket(tls, task.cancel);
    };
  int _remaining = 16 * 1024 * 1024;
  bool _closed = false;
  void close() {
    if (_closed) return;
    _closed = true;
    _client.close(force: true);
  }

  Future<({Uri url, Uint8List data, bool page})> _get(Uri uri,
      {bool allowPage = false}) async {
    for (int i = 0; i <= 3; i++) {
      if (_closed || !_publicSite(uri) || _remaining <= 0) {
        throw const FormatException();
      }
      final request = await _client.getUrl(uri);
      request.followRedirects = false;
      final response = await request.close();
      if (response.isRedirect) {
        final target = response.headers.value(HttpHeaders.locationHeader);
        await response.listen(null).cancel();
        if (target == null) throw const FormatException();
        uri = uri.resolve(target).removeFragment();
        continue;
      }
      if (response.statusCode != 200) {
        await response.listen(null).cancel();
        throw HttpException('HTTP ${response.statusCode}');
      }
      final mime = response.headers.contentType?.mimeType;
      final page =
          allowPage && (mime == 'text/html' || mime == 'application/xhtml+xml');
      final limit = page ? 2 * 1024 * 1024 : 6 * 1024 * 1024;
      if (response.contentLength > limit ||
          (!page &&
              !const {
                'image/jpeg',
                'image/png',
                'image/webp',
                'application/octet-stream'
              }.contains(mime))) {
        await response.listen(null).cancel();
        throw const FormatException();
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        _remaining -= chunk.length;
        if (_remaining < 0 || bytes.length + chunk.length > limit) {
          throw const FormatException();
        }
        bytes.add(chunk);
      }
      final data = bytes.takeBytes();
      if (!page && !isBottleImage(data)) throw const FormatException();
      return (url: uri, data: data, page: page);
    }
    throw const FormatException();
  }

  Stream<PortraitOption> find(String input) async* {
    final uri = Uri.tryParse(input.trim())?.removeFragment();
    final timer = Timer(const Duration(seconds: 32), close);
    try {
      if (uri == null || !_publicSite(uri)) throw const FormatException();
      final first =
          await _get(uri, allowPage: true).timeout(const Duration(seconds: 12));
      final links = first.page
          ? pictureLinks(
              first.url, utf8.decode(first.data, allowMalformed: true))
          : [first.url];
      int shown = 0;
      for (final link in links) {
        if (_closed || _remaining <= 0 || shown >= 5) break;
        try {
          final file = first.page
              ? await _get(link).timeout(const Duration(seconds: 7))
              : first;
          final pixels = await makePortrait(file.data);
          if (pixels != null && !_closed) {
            shown++;
            yield (image: file.data, pixels: pixels, host: file.url.host);
          }
        } on Exception {
          // One unavailable or malformed image need not hide the other choices.
          continue;
        }
      }
    } finally {
      timer.cancel();
      close();
    }
  }
}
