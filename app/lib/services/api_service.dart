import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models/place.dart';
import '../models/recognition_result.dart';
import '../models/scan_record.dart';

/// Veškerá komunikace se serverem je tady, zbytek appky volá jen tyhle metody.
class ApiService {
  static const _prefsKey = 'api_url';
  static const _tokenKey = 'auth_token';
  static const _visitorKey = 'visitor_id';
  static const _modelKey = 'selected_model';

  String baseUrl;
  String? authToken;
  String? visitorId;
  String? username;
  bool serverSavePhotos;
  String selectedModel;
  String serverModelBackend;
  bool _hasLocalModelChoice = false;

  ApiService({
    String? baseUrl,
    this.authToken,
    this.visitorId,
    this.username,
    this.serverSavePhotos = true,
    this.selectedModel = 'vit',
    this.serverModelBackend = 'vit',
  }) : baseUrl = baseUrl ?? AppConfig.defaultApiUrl;

  bool get isLoggedIn => username != null;

  Map<String, String> get authHeaders => {
        if (authToken != null) 'Authorization': 'Bearer $authToken',
        if (visitorId != null) 'X-Visitor-Id': visitorId!,
      };

  /// Načte adresu serveru, vybraný model, anonymní ID návštěvníka a ověří přihlášení.
  Future<void> loadSavedUrl() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString(_prefsKey) ?? baseUrl;
    authToken = prefs.getString(_tokenKey) ?? authToken;
    visitorId = prefs.getString(_visitorKey) ?? visitorId;
    final savedModel = prefs.getString(_modelKey);
    if (savedModel == 'vit' || savedModel == 'yolo') {
      selectedModel = savedModel!;
      _hasLocalModelChoice = true;
    }
    await isOnline();
    await refreshAuth();
  }

  Future<void> saveUrl(String url) async {
    baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, baseUrl);
    await refreshAuth();
  }

  /// Zjistí ze serveru, zda je aktuální uživatel přihlášen (cookie na webu nebo Bearer token).
  Future<void> refreshAuth() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/v1/auth/me'), headers: authHeaders)
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if (body['authenticated'] == true) {
          username = body['username'] as String?;
          serverSavePhotos = body['save_photos'] as bool? ?? true;
          final mb = body['model_backend'] as String?;
          if (mb == 'vit' || mb == 'yolo') {
            serverModelBackend = mb!;
            if (!_hasLocalModelChoice) selectedModel = mb;
          }
          return;
        }
        username = null;
      } else if (res.statusCode == 401) {
        username = null;
      }
    } catch (_) {
      // server nedostupný -> necháme aktuální stav beze změny
    }
  }

  /// Přihlášení uživatele (nastaví HttpOnly cookie v prohlížeči a uloží token).
  Future<void> login(String user, String password) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/v1/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': user.trim(), 'password': password}),
        )
        .timeout(AppConfig.requestTimeout);
    final body = _decode(res);
    username = body['username'] as String?;
    serverSavePhotos = body['save_photos'] as bool? ?? true;
    final mb = body['model_backend'] as String?;
    if (mb == 'vit' || mb == 'yolo') {
      serverModelBackend = mb!;
      if (!_hasLocalModelChoice) selectedModel = mb;
    }
    final token = body['token'] as String?;
    if (token != null && token.isNotEmpty) {
      authToken = token;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
    }
  }

  /// Odhlášení uživatele.
  Future<void> logout() async {
    try {
      await http
          .post(Uri.parse('$baseUrl/api/v1/auth/logout'), headers: authHeaders)
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    authToken = null;
    username = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  /// Zapne/vypne ukládání fotek na serveru (jen pro přihlášeného uživatele).
  Future<bool> setServerSavePhotos(bool enabled) async {
    final res = await http
        .patch(
          Uri.parse('$baseUrl/api/v1/admin/settings'),
          headers: {'Content-Type': 'application/json', ...authHeaders},
          body: jsonEncode({'save_photos': enabled}),
        )
        .timeout(AppConfig.requestTimeout);
    final body = _decode(res);
    serverSavePhotos = body['save_photos'] as bool? ?? enabled;
    return serverSavePhotos;
  }

  /// Nastaví model pro rozpoznávání ('vit' nebo 'yolo').
  /// Uloží volbu lokálně a přihlášenému adminovi ji zároveň propíše jako výchozí na server.
  Future<String> setSelectedModel(String backend) async {
    final clean = backend == 'yolo' ? 'yolo' : 'vit';
    selectedModel = clean;
    _hasLocalModelChoice = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modelKey, clean);

    if (isLoggedIn) {
      final res = await http
          .patch(
            Uri.parse('$baseUrl/api/v1/admin/settings'),
            headers: {'Content-Type': 'application/json', ...authHeaders},
            body: jsonEncode({'model_backend': clean}),
          )
          .timeout(AppConfig.requestTimeout);
      final body = _decode(res);
      final serverVal = body['model_backend'] as String?;
      if (serverVal == 'vit' || serverVal == 'yolo') {
        serverModelBackend = serverVal!;
      }
    }
    return selectedModel;
  }

  /// Vrátí krátkodobý podepsaný odkaz ke stažení Android aplikace (.apk) pro přihlášeného admina.
  Future<String> getApkDownloadUrl() async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/v1/admin/apk-link'),
          headers: authHeaders,
        )
        .timeout(AppConfig.requestTimeout);
    final body = _decode(res);
    final rel = body['url'] as String? ?? '/download/recycle-ai.apk';
    return resolveUrl(rel);
  }

  String resolveUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return '$cleanBase$cleanPath';
  }

  /// Ověří, že server běží, a načte výchozí model serveru.
  Future<bool> isOnline() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/v1/health'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        try {
          final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          final mb = body['model_backend'] as String?;
          if (mb == 'vit' || mb == 'yolo') {
            serverModelBackend = mb!;
            if (!_hasLocalModelChoice) selectedModel = mb;
          }
        } catch (_) {}
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Pošle fotku na server a vrátí, co na ní AI poznala.
  /// Při [force] = true přeskočí filtr „neodpad“ (když uživatel potvrdí, že se AI plete).
  Future<RecognitionResult> recognize(XFile photo, {bool force = false}) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/v1/recognize'),
    );
    request.headers.addAll(authHeaders);
    request.fields['model'] = selectedModel;
    if (force) request.fields['force'] = 'true';
    final bytes = await photo.readAsBytes();
    request.files.add(http.MultipartFile.fromBytes(
      'image',
      bytes,
      filename: photo.name,
      contentType: _contentType(photo.name),
    ));

    final streamed = await request.send().timeout(AppConfig.requestTimeout);
    final res = await http.Response.fromStream(streamed);
    final result = RecognitionResult.fromJson(_decode(res));
    if (result.visitorId != null && result.visitorId!.isNotEmpty && result.visitorId != visitorId) {
      visitorId = result.visitorId;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_visitorKey, visitorId!);
    }
    return result;
  }

  /// Doplní navržené nejbližší místo k právě pořízenému skenu (pomocí jednorázového tokenu).
  Future<void> attachPlaceWithToken(String placeToken, Place nearestPlace) async {
    await http
        .post(
          Uri.parse('$baseUrl/api/v1/scans/place'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'place_token': placeToken,
            'nearest_place': nearestPlace.toJson(),
          }),
        )
        .timeout(const Duration(seconds: 10));
  }

  /// Druhy odpadu (pro filtr na mapě a v přehledu).
  Future<List<WasteCategory>> categories() async {
    final res = await http
        .get(Uri.parse('$baseUrl/api/v1/categories'))
        .timeout(AppConfig.requestTimeout);
    if (res.statusCode != 200) throw ApiException('Chyba serveru (${res.statusCode})');
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
    return list.map((c) => WasteCategory.fromJson(c as Map<String, dynamic>)).toList();
  }

  /// Trénovací štítky odpadu (pro okamžité doučení modelu ViT).
  Future<List<WasteLabel>> labels() async {
    final res = await http
        .get(Uri.parse('$baseUrl/api/v1/labels'))
        .timeout(AppConfig.requestTimeout);
    if (res.statusCode != 200) throw ApiException('Chyba serveru (${res.statusCode})');
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
    return list.map((l) => WasteLabel.fromJson(l as Map<String, dynamic>)).toList();
  }

  /// Schválí fotku pro okamžité doučení ViT (spočítá a uloží embedding na serveru).
  Future<ScanRecord> approveVitExample(int scanId, String label) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/v1/admin/vit-examples/$scanId'),
          headers: {'Content-Type': 'application/json', ...authHeaders},
          body: jsonEncode({'label': label}),
        )
        .timeout(AppConfig.requestTimeout);
    return ScanRecord.fromJson(_decode(res));
  }

  /// Odebere fotku z paměti doučení ViT.
  Future<void> removeVitExample(int scanId) async {
    final res = await http
        .delete(
          Uri.parse('$baseUrl/api/v1/admin/vit-examples/$scanId'),
          headers: authHeaders,
        )
        .timeout(AppConfig.requestTimeout);
    _decode(res);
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

  /// Seznam uložených nafocených obalů a rozhodnutí AI (jen přihlášený uživatel).
  Future<HistoryPage> history({
    String? category,
    int limit = 50,
    int offset = 0,
  }) async {
    final params = <String, String>{
      'limit': '$limit',
      'offset': '$offset',
    };
    if (category != null && category.isNotEmpty) {
      params['category'] = category;
    }
    final uri = Uri.parse('$baseUrl/api/v1/history').replace(queryParameters: params);
    final res = await http.get(uri, headers: authHeaders).timeout(AppConfig.requestTimeout);
    return HistoryPage.fromJson(_decode(res));
  }

  /// Ruční uložení nafoceného obalu a rozhodnutí AI (jen přihlášený uživatel).
  Future<ScanRecord> saveHistory({
    required XFile photo,
    required RecognitionResult result,
    Place? nearestPlace,
    String? userCategory,
    String? userNote,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/v1/history'),
    );
    request.headers.addAll(authHeaders);
    final payload = <String, dynamic>{
      'label': result.label,
      'name': result.name,
      'confidence': result.confidence,
      'model': result.model,
      'category_key': result.category.key,
      'box': boxToList(result.box),
      'detections': result.detections.map((d) => d.toJson()).toList(),
      if (nearestPlace != null) 'nearest_place': nearestPlace.toJson(),
      if (userCategory != null && userCategory.isNotEmpty) 'user_category': userCategory,
      if (userNote != null && userNote.trim().isNotEmpty) 'user_note': userNote.trim(),
    };
    request.fields['payload'] = jsonEncode(payload);
    final bytes = await photo.readAsBytes();
    request.files.add(http.MultipartFile.fromBytes(
      'image',
      bytes,
      filename: photo.name,
      contentType: _contentType(photo.name),
    ));

    final streamed = await request.send().timeout(AppConfig.requestTimeout);
    final res = await http.Response.fromStream(streamed);
    return ScanRecord.fromJson(_decode(res, expectedStatus: 201));
  }

  /// Doplnění poznámky / návrhu kategorie nebo nejbližšího místa (jen přihlášený uživatel).
  Future<ScanRecord> updateHistory(
    int scanId, {
    Place? nearestPlace,
    String? userCategory,
    String? userNote,
    bool includeUserCategory = false,
    bool includeUserNote = false,
  }) async {
    final body = <String, dynamic>{};
    if (nearestPlace != null) body['nearest_place'] = nearestPlace.toJson();
    if (includeUserCategory) body['user_category'] = userCategory ?? '';
    if (includeUserNote) body['user_note'] = userNote ?? '';

    final res = await http
        .patch(
          Uri.parse('$baseUrl/api/v1/history/$scanId'),
          headers: {'Content-Type': 'application/json', ...authHeaders},
          body: jsonEncode(body),
        )
        .timeout(AppConfig.requestTimeout);
    return ScanRecord.fromJson(_decode(res));
  }

  Future<void> deleteHistory(int scanId) async {
    final res = await http
        .delete(Uri.parse('$baseUrl/api/v1/history/$scanId'), headers: authHeaders)
        .timeout(AppConfig.requestTimeout);
    _decode(res);
  }

  /// JSON z odpovědi, nebo ApiException s hláškou ze serveru ("detail").
  static Map<String, dynamic> _decode(http.Response res, {int expectedStatus = 200}) {
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      body = null;
    }
    final ok = res.statusCode == expectedStatus ||
        (expectedStatus == 201 && res.statusCode == 200);
    if (!ok || body is! Map<String, dynamic>) {
      final detail = body is Map ? body['detail'] : null;
      final canForce = body is Map && body['can_force'] == true;
      throw ApiException(
        detail is String ? detail : 'Chyba serveru (${res.statusCode})',
        canForce: canForce,
      );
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
  final bool canForce;
  ApiException(this.message, {this.canForce = false});
  @override
  String toString() => message;
}
