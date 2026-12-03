/// Odpověď serveru na POST /api/v1/recognize (viz server/app/main.py).
class RecognitionResult {
  final String label;
  final String name;
  final double confidence;
  final String bin;
  final String binColor;
  final String tip;
  final bool isUncommon;
  final List<Alternative> alternatives;

  RecognitionResult({
    required this.label,
    required this.name,
    required this.confidence,
    required this.bin,
    required this.binColor,
    required this.tip,
    required this.isUncommon,
    required this.alternatives,
  });

  factory RecognitionResult.fromJson(Map<String, dynamic> json) {
    return RecognitionResult(
      label: json['label'] as String,
      name: json['name'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      bin: json['bin'] as String,
      binColor: json['bin_color'] as String,
      tip: json['tip'] as String,
      isUncommon: json['is_uncommon'] as bool,
      alternatives: (json['alternatives'] as List<dynamic>)
          .map((a) => Alternative.fromJson(a as Map<String, dynamic>))
          .toList(),
    );
  }
}

class Alternative {
  final String label;
  final String name;
  final double confidence;

  Alternative({required this.label, required this.name, required this.confidence});

  factory Alternative.fromJson(Map<String, dynamic> json) => Alternative(
        label: json['label'] as String,
        name: json['name'] as String,
        confidence: (json['confidence'] as num).toDouble(),
      );
}
