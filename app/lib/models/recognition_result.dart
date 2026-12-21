import 'dart:ui' show Color, Rect;

/// Odpověď serveru na POST /api/v1/recognize (viz server/app/main.py).
class RecognitionResult {
  final String label;
  final String name;
  final double confidence;
  final WasteCategory category;
  final Rect? box;
  final List<Detection> detections;
  final String model;
  final int? scanId;
  final String? placeToken;
  final String? visitorId;

  RecognitionResult({
    required this.label,
    required this.name,
    required this.confidence,
    required this.category,
    required this.box,
    required this.detections,
    required this.model,
    this.scanId,
    this.placeToken,
    this.visitorId,
  });

  factory RecognitionResult.fromJson(Map<String, dynamic> json) {
    return RecognitionResult(
      label: json['label'] as String,
      name: json['name'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      category: WasteCategory.fromJson(json['category'] as Map<String, dynamic>),
      box: parseBox(json['box']),
      detections: (json['detections'] as List<dynamic>? ?? const [])
          .map((d) => Detection.fromJson(d as Map<String, dynamic>))
          .toList(),
      model: json['model'] as String? ?? '',
      scanId: (json['scan_id'] as num?)?.toInt(),
      placeToken: json['place_token'] as String?,
      visitorId: json['visitor_id'] as String?,
    );
  }
}

/// Kam s tím: např. key "plast", name "Plast", bin "Žlutý kontejner".
class WasteCategory {
  final String key;
  final String name;
  final String bin;
  final String tip;
  final Color color;

  /// false = nehledá se na mapě (směsný odpad patří do popelnice doma).
  final bool hasPlaces;

  WasteCategory({
    required this.key,
    required this.name,
    required this.bin,
    this.tip = '',
    required this.color,
    required this.hasPlaces,
  });

  factory WasteCategory.fromJson(Map<String, dynamic> json) => WasteCategory(
        key: json['key'] as String,
        name: json['name'] as String,
        bin: json['bin'] as String,
        tip: json['tip'] as String? ?? '',
        color: parseHexColor(json['color'] as String),
        hasPlaces: json['has_places'] as bool,
      );
}

class Detection {
  final String label;
  final String name;
  final double confidence;

  /// Rámeček v rozsahu 0–1 vůči fotce (null = model jen klasifikuje).
  final Rect? box;

  Detection({
    required this.label,
    required this.name,
    required this.confidence,
    required this.box,
  });

  factory Detection.fromJson(Map<String, dynamic> json) => Detection(
        label: json['label'] as String,
        name: json['name'] as String,
        confidence: (json['confidence'] as num).toDouble(),
        box: parseBox(json['box']),
      );

  Map<String, dynamic> toJson() => {
        'label': label,
        'name': name,
        'confidence': confidence,
        'box': boxToList(box),
      };
}

Rect? parseBox(dynamic raw) {
  if (raw is! List || raw.length != 4) return null;
  final v = raw.map((e) => (e as num).toDouble()).toList();
  return Rect.fromLTRB(v[0], v[1], v[2], v[3]);
}

List<double>? boxToList(Rect? box) =>
    box == null ? null : [box.left, box.top, box.right, box.bottom];

Color parseHexColor(String hex) =>
    Color(int.parse(hex.replaceFirst('#', ''), radix: 16) | 0xFF000000);
