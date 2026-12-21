import 'dart:ui' show Rect;

import 'place.dart';
import 'recognition_result.dart';

/// Jeden uložený záznam nafoceného obalu a rozhodnutí AI (GET /api/v1/history).
class ScanRecord {
  final int id;
  final DateTime createdAt;
  final String imageUrl;
  final String label;
  final String name;
  final double confidence;
  final String model;
  final WasteCategory category;
  final Rect? box;
  final List<Detection> detections;
  final Place? nearestPlace;
  final WasteCategory? userCategory;
  final String? userNote;
  final bool vitApproved;
  final String? vitLabel;
  final String? vitLabelName;

  ScanRecord({
    required this.id,
    required this.createdAt,
    required this.imageUrl,
    required this.label,
    required this.name,
    required this.confidence,
    required this.model,
    required this.category,
    required this.box,
    required this.detections,
    this.nearestPlace,
    this.userCategory,
    this.userNote,
    this.vitApproved = false,
    this.vitLabel,
    this.vitLabelName,
  });

  factory ScanRecord.fromJson(Map<String, dynamic> json) {
    final parsedDate = DateTime.tryParse(json['created_at'] as String? ?? '');
    return ScanRecord(
      id: (json['id'] as num).toInt(),
      createdAt: (parsedDate ?? DateTime.now()).toLocal(),
      imageUrl: json['image_url'] as String,
      label: json['label'] as String,
      name: json['name'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      model: json['model'] as String? ?? '',
      category: WasteCategory.fromJson(json['category'] as Map<String, dynamic>),
      box: parseBox(json['box']),
      detections: (json['detections'] as List<dynamic>? ?? const [])
          .map((d) => Detection.fromJson(d as Map<String, dynamic>))
          .toList(),
      nearestPlace: json['nearest_place'] is Map<String, dynamic>
          ? Place.fromJson(json['nearest_place'] as Map<String, dynamic>)
          : null,
      userCategory: json['user_category'] is Map<String, dynamic>
          ? WasteCategory.fromJson(json['user_category'] as Map<String, dynamic>)
          : null,
      userNote: json['user_note'] as String?,
      vitApproved: json['vit_approved'] == true,
      vitLabel: json['vit_label'] as String?,
      vitLabelName: json['vit_label_name'] as String?,
    );
  }
}

class WasteLabel {
  final String key;
  final String name;
  final String categoryKey;
  final String categoryName;
  final String bin;

  const WasteLabel({
    required this.key,
    required this.name,
    required this.categoryKey,
    required this.categoryName,
    required this.bin,
  });

  factory WasteLabel.fromJson(Map<String, dynamic> json) => WasteLabel(
        key: json['key'] as String,
        name: json['name'] as String,
        categoryKey: json['category_key'] as String,
        categoryName: json['category_name'] as String,
        bin: json['bin'] as String,
      );
}

class HistoryPage {
  final List<ScanRecord> items;
  final int total;
  final Map<String, int> counts;
  final String scope;
  final int vitExamplesCount;

  HistoryPage({
    required this.items,
    required this.total,
    required this.counts,
    this.scope = 'own',
    this.vitExamplesCount = 0,
  });

  factory HistoryPage.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['counts'] as Map<String, dynamic>? ?? const {};
    return HistoryPage(
      items: (json['items'] as List<dynamic>? ?? const [])
          .map((e) => ScanRecord.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? 0,
      counts: rawCounts.map((k, v) => MapEntry(k, (v as num).toInt())),
      scope: json['scope'] as String? ?? 'own',
      vitExamplesCount: (json['vit_examples_count'] as num?)?.toInt() ?? 0,
    );
  }

  bool get isAllUsers => scope == 'all';
  int get totalAll => counts.values.fold(0, (a, b) => a + b);
}
