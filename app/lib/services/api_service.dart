import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models/place.dart';
import '../models/recognition_result.dart';

/// Veškerá komunikace se serverem je tady, zbytek appky volá jen tyhle metody.
class ApiService {
  static const _prefsKey = 'api_url';

  String baseUrl;

  ApiService({String? baseUrl}) : baseUrl = baseUrl ?? AppConfig.defaultApiUrl;

  /// Načte adresu serveru uloženou v telefonu (pokud ji uživatel změnil).
  Future<void> loadSavedUrl() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString(_prefsKey) ?? baseUrl;
  }

  Future<void> saveUrl(String url) async {
    baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, baseUrl);
  }

  /// Ověří, že server běží.
  Future<bool> isOnline() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/v1/health'))
          .timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Pošle fotku na server a vrátí, co na ní AI poznala.
  Future<RecognitionResult> recognize(XFile photo) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/v1/recognize'),
    );
    final bytes = await photo.readAsBytes();
    request.files.add(http.MultipartFile.fromBytes(
      'image',
      bytes,
      filename: photo.name,
      contentType: _contentType(photo.name),
    ));

    final streamed = await request.send().timeout(AppConfig.requestTimeout);
    final res = await http.Response.fromStream(streamed);
    return RecognitionResult.fromJson(_decode(res));
  }

  /// Druhy odpadu (pro filtr na mapě).
  Future<List<WasteCategory>> categories() async {
    final res = await http
        .get(Uri.parse('$baseUrl/api/v1/categories'))
        .timeout(AppConfig.requestTimeout);
    if (res.statusCode != 200) throw ApiException('Chyba serveru (${res.statusCode})');
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
    return list.map((c) => WasteCategory.fromJson(c as Map<String, dynamic>)).toList();
  }

  /// Nejbližší místa, kam se dá odpad dané kategorie vyhodit.
  Future<PlacesResult> nearestPlaces({
    required String category,
    required double lat,
    required double lon,
    int limit = 5,
  }) async {
    final uri = Uri.parse('$baseUrl/api/v1/places').replace(queryParameters: {
      'category': category,
      'lat': '$lat',
      'lon': '$lon',
      'limit': '$limit',
    });
    final res = await http.get(uri).timeout(AppConfig.requestTimeout);
    return PlacesResult.fromJson(_decode(res));
  }

  /// JSON z odpovědi, nebo ApiException s hláškou ze serveru ("detail").
  static Map<String, dynamic> _decode(http.Response res) {
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      body = null; // server neposlal JSON (např. chyba proxy)
    }
    if (res.statusCode != 200 || body is! Map<String, dynamic>) {
      final detail = body is Map ? body['detail'] : null;
      throw ApiException(detail is String ? detail : 'Chyba serveru (${res.statusCode})');
    }
    return body;
  }

  static MediaType _contentType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}
