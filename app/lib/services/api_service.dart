import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';

import '../config.dart';
import '../models/recognition_result.dart';

/// Veškerá komunikace se serverem je tady, zbytek appky volá jen tyhle metody.
class ApiService {
  final String baseUrl;

  ApiService({String? baseUrl}) : baseUrl = baseUrl ?? AppConfig.apiUrl;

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
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      body = null; // server neposlal JSON (např. chyba proxy)
    }

    if (res.statusCode != 200 || body is! Map<String, dynamic>) {
      final detail = body is Map ? body['detail'] : null;
      throw ApiException(detail?.toString() ?? 'Chyba serveru (${res.statusCode})');
    }
    return RecognitionResult.fromJson(body);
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
