import 'package:miruvor/core/models/wine_type.dart';

const maxLabelBytes = 10 * 1024 * 1024;

/// Only fields that a user can review on the wine form. Never database IDs.
class LabelDraft {
  const LabelDraft(
      {this.name,
      this.producer,
      this.country,
      this.region,
      this.type,
      this.vintage,
      this.grapes = const []});

  final String? name, producer, country, region;
  final WineType? type;
  // Only a printed four-digit vintage or explicit NV. Null means unreadable.
  final String? vintage;
  final List<String> grapes;

  static const fields = {
    'name',
    'producer',
    'country',
    'region',
    'type',
    'vintage',
    'grapes'
  };

  factory LabelDraft.parse(Object? raw) {
    if (raw is! Map<String, dynamic> ||
        raw.length != fields.length ||
        !fields.every(raw.containsKey)) {
      throw const FormatException('Invalid label fields');
    }
    String clean(Object? value) {
      if (value is! String ||
          value.trim().isEmpty ||
          value.length > 160 ||
          value.contains(RegExp(r'[\x00-\x1f]'))) {
        throw const FormatException('Invalid label text');
      }
      return value.trim();
    }

    String? field(String key) => raw[key] == null ? null : clean(raw[key]);
    final vintage = field('vintage');
    if (vintage != null &&
        vintage != 'NV' &&
        (!RegExp(r'^[1-9][0-9]{3}$').hasMatch(vintage) ||
            int.parse(vintage) > DateTime.now().year)) {
      throw const FormatException('Invalid vintage');
    }
    final type = field('type');
    final grapes = raw['grapes'];
    if ((type != null && !WineType.values.any((v) => v.name == type)) ||
        grapes is! List ||
        grapes.length > 30) {
      throw const FormatException('Invalid wine type or grapes');
    }
    return LabelDraft(
        name: field('name'),
        producer: field('producer'),
        country: field('country'),
        region: field('region'),
        vintage: vintage,
        type: type == null ? null : WineType.values.byName(type),
        grapes: grapes.map(clean).toSet().toList());
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'producer': producer,
        'country': country,
        'region': region,
        'type': type?.name,
        'vintage': vintage,
        'grapes': grapes,
      };
}
