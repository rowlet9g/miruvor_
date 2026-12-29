import 'dart:convert';
import 'dart:typed_data';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

/// Accept numeric input only at the user input boundary. A search citation
/// or a page's structured data must still contain the full HTTPS URL.
Uri? dailyshotInput(String input) {
  final value = input.trim();
  return RegExp(r'^[1-9][0-9]{0,11}$').hasMatch(value)
      ? Uri.https('dailyshot.co', '/m/item/$value')
      : dailyshotUrl(value);
}

/// Public product URLs only. Discard tracking parameters, local
/// pickup selections and fragments so comparisons refer to the same listing.
Uri? dailyshotUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'dailyshot.co' ||
      uri.userInfo.isNotEmpty ||
      uri.port != 443 ||
      !RegExp(r'^/m/item/[1-9]\d{0,11}/?$').hasMatch(uri.path)) {
    return null;
  }
  return Uri.https('dailyshot.co', '/m/item/${uri.pathSegments[2]}');
}

bool _photoAllowed(Uri u) =>
    u.scheme == 'https' &&
    u.port == 443 &&
    u.userInfo.isEmpty &&
    u.host == 'd1e2y5wc27crnp.cloudfront.net' &&
    !u.hasQuery &&
    !u.hasFragment &&
    RegExp(r'^/media/core/product/(?:thumbnail/)?[\w-]+\.(?:webp|jpeg|jpg|png)$')
        .hasMatch(u.path);

class Listing {
  const Listing(
      {required this.url,
      required this.name,
      this.price,
      this.ml,
      this.image,
      this.displayPrice,
      this.sellers});
  final Uri url;
  final String name;
  final int? price, ml, displayPrice, sellers;
  final Uri? image;
  factory Listing.parse(Uri url, String page, {DateTime? now}) {
    final doc = html.parse(page);
    final products = doc.querySelectorAll('script[type="application/ld+json"]');
    for (final script in products) {
      dynamic data;
      try {
        data = jsonDecode(script.text);
      } on FormatException {
        continue;
      }
      if (data is! Map ||
          data['@type'] != 'Product' ||
          dailyshotUrl(data['url'].toString()) != url ||
          data['name'] is! String ||
          !data['category'].toString().contains('와인')) {
        continue;
      }
      final name = (data['name'] as String).trim();
      if (name.isEmpty || name.length > 180) continue;
      final offers = data['offers'];
      int? positive(dynamic v) {
        final n = int.tryParse(v.toString());
        return n != null && n > 0 && n <= 999999999 ? n : null;
      }

      int? price, display, sellers, ml;
      if (offers is Map &&
          offers['priceCurrency'] == 'KRW' &&
          offers['availability'] == 'https://schema.org/InStock') {
        final expires = DateTime.tryParse(offers['priceValidUntil'].toString());
        if (offers['priceValidUntil'] == null ||
            (expires != null &&
                (now ?? DateTime.now())
                    .toUtc()
                    .add(const Duration(hours: 9))
                    .isBefore(DateTime.utc(
                        expires.year, expires.month, expires.day + 1)))) {
          display = positive(offers['price']);
          sellers = positive(offers['offerCount']);
          price = positive(offers['lowPrice']) ?? display;
          if (price != null && display != null && price > display) {
            price = display;
          }
        }
      }
      final props = data['additionalProperty'];
      if (props is List) {
        for (final p in props.whereType<Map>()) {
          if (p['name'] == '용량') {
            final m = RegExp(r'^(\d+)\s*ml$', caseSensitive: false)
                .firstMatch(p['value'].toString().trim());
            if (m != null) ml = positive(m.group(1));
          }
        }
      }
      final img =
          doc.querySelector('meta[property="og:image"]')?.attributes['content'];
      final image = Uri.tryParse(img ?? '');
      return Listing(
          url: url,
          name: name,
          price: price,
          displayPrice: display,
          sellers: sellers,
          ml: ml,
          image: image != null && _photoAllowed(image) ? image : null);
    }
    throw const FormatException('상품 정보를 찾지 못했습니다.');
  }
}

/// Dailyshot's public search treats e.g. BARÓN and BARON differently.
String shopQuery(String name) {
  const groups = {
    'a': 'àáâãäå',
    'c': 'çč',
    'e': 'èéêëě',
    'i': 'ìíîï',
    'n': 'ñ',
    'o': 'òóôõöø',
    'u': 'ùúûü',
    'y': 'ýÿ',
    's': 'š',
    'z': 'ž',
    'ae': 'æ',
    'oe': 'œ',
    'ss': 'ß'
  };
  var query =
      name.trim().toLowerCase().replaceAll(RegExp(r'[\u0300-\u036f]'), '');
  for (final group in groups.entries) {
    query = query.replaceAll(RegExp('[${group.value}]'), group.key);
  }
  return query.replaceAll(RegExp(r'\s+'), ' ');
}

typedef ProductCandidate = ({String name, Uri url});

List<ProductCandidate> productCandidates(String page) {
  final matches = <Uri, ProductCandidate>{};
  for (final link in html.parse(page).querySelectorAll('a[href]')) {
    final href = link.attributes['href']!;
    final url = dailyshotUrl(
        href.startsWith('/m/item/') ? 'https://dailyshot.co$href' : href);
    final name = link.querySelector('img[alt]')?.attributes['alt']?.trim();
    if (url == null || name == null || name.isEmpty || name.length > 180) {
      continue;
    }
    matches[url] = (name: name, url: url);
    if (matches.length == 10) break;
  }
  return matches.values.toList();
}

class Dailyshot {
  Dailyshot({http.Client Function()? createClient})
      : _createClient = createClient ?? http.Client.new;
  final http.Client Function() _createClient;

  Future<List<ProductCandidate>> search(String name) async {
    final query = shopQuery(name);
    if (query.isEmpty || query.length > 180) throw const FormatException();
    final url = Uri.https('dailyshot.co', '/m/search/result', {'q': query});
    return productCandidates(utf8.decode(await _read(url, false)));
  }

  Future<Listing> load(Uri uri) async {
    final url = dailyshotUrl(uri.toString());
    if (url == null) throw const FormatException();
    final bytes = await _read(url, false);
    return Listing.parse(url, utf8.decode(bytes));
  }

  Future<Uint8List> photo(Uri uri) async {
    if (!_photoAllowed(uri)) throw const FormatException();
    return _read(uri, true);
  }

  Future<Uint8List> _read(Uri uri, bool image) async {
    // Never use the authenticated label client for public pages or images.
    final client = _createClient();
    Future<Uint8List> read() async {
      final response =
          await client.send(http.Request('GET', uri)..followRedirects = false);
      final content =
          response.headers['content-type']?.split(';').first.toLowerCase();
      if (response.statusCode != 200 ||
          (image
              ? !const {
                  'image/jpeg',
                  'image/png',
                  'image/webp',
                  'application/octet-stream'
                }.contains(content)
              : content != 'text/html')) {
        throw const FormatException();
      }
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        if (buffer.length + chunk.length > 2 * 1024 * 1024) {
          throw const FormatException();
        }
        buffer.add(chunk);
      }
      final bytes = buffer.takeBytes();
      if (image) {
        bool tag(int offset, List<int> value) {
          if (bytes.length < offset + value.length) return false;
          for (int i = 0; i < value.length; i++) {
            if (bytes[offset + i] != value[i]) return false;
          }
          return true;
        }

        if (!((tag(0, 'RIFF'.codeUnits) && tag(8, 'WEBP'.codeUnits)) ||
            tag(0, [255, 216, 255]) ||
            tag(0, [137, 80, 78, 71, 13, 10, 26, 10]))) {
          throw const FormatException();
        }
      }
      return bytes;
    }

    try {
      return await read().timeout(const Duration(seconds: 14));
    } finally {
      client.close();
    }
  }
}
