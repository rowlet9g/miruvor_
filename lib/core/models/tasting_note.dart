enum BuyAgain { yes, no, unsure }

class TastingNote {
  const TastingNote({
    required this.id,
    required this.wineId,
    this.externalTasting,
    this.tastedAt,
    this.rating,
    this.bottleId,
    this.imagePath,
    this.aroma,
    this.palate,
    this.pairing,
    this.acidity,
    this.tannin,
    this.body,
    this.sweetness,
    this.memo,
    this.buyAgain,
  });

  final String id;
  final String wineId;
  final String? bottleId;
  final bool? externalTasting;
  final DateTime? tastedAt;
  final double? rating;
  final String? imagePath;
  final String? aroma;
  final String? palate;
  final String? pairing;
  final int? acidity;
  final int? tannin;
  final int? body;
  final int? sweetness;
  final String? memo;
  final BuyAgain? buyAgain;

  String get displayRating =>
      rating == null ? '미평가' : '${rating!.toStringAsFixed(1)} / 5.0';
}
