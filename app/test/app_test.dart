import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:recycle_ai/models/place.dart';
import 'package:recycle_ai/models/recognition_result.dart';
import 'package:recycle_ai/models/scan_record.dart';
import 'package:recycle_ai/main.dart';
import 'package:recycle_ai/screens/result_screen.dart';
import 'package:recycle_ai/services/api_service.dart';

// Skutečná odpověď serveru (POST /api/v1/recognize, detekční model)
const recognizeJson = '''
{"label":"small_electronics","name":"Elektronika","confidence":0.94,
 "category":{"key":"elektro","name":"Elektro","bin":"Červený kontejner na elektro / sběrný dvůr","color":"#C62828","has_places":true},
 "box":[0.0047,0.2124,0.983,0.6745],
 "detections":[{"label":"small_electronics","name":"Elektronika","confidence":0.94,"box":[0.0047,0.2124,0.983,0.6745]}],
 "model":"yolo11n.pt (detect)"}
''';

// Klasifikační model – bez rámečků, kategorie bez míst na mapě
const classifyJson = '''
{"label":"receipt","name":"Účtenka","confidence":0.81,
 "category":{"key":"smesny","name":"Směsný odpad","bin":"Černá popelnice na směsný odpad (doma)","color":"#212121","has_places":false},
 "box":null,
 "detections":[{"label":"receipt","name":"Účtenka","confidence":0.81,"box":null},
               {"label":"paper","name":"Papír","confidence":0.1,"box":null}],
 "model":"waste.pt (classify)"}
''';

// Skutečná odpověď serveru (GET /api/v1/places)
const placesJson = '''
{"category":"sklo","places":[{"id":"node/2985515572","lat":49.836574,"lon":18.294404,"kind":"container",
 "name":"","address":"října 13","opening_hours":"","distance_m":186},
 {"id":"way/1","lat":49.84,"lon":18.3,"kind":"centre","name":"Eko sběrna","address":"","opening_hours":"Mo-Fr 08:00-18:00","distance_m":1530}],
 "source":"© přispěvatelé OpenStreetMap (ODbL)"}
''';

// 1×1 PNG
final pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

class FakeApi extends ApiService {
  FakeApi() : super(baseUrl: 'http://localhost:1');

  @override
  Future<PlacesResult> nearestPlaces({
    required String category,
    required double lat,
    required double lon,
    int limit = 5,
  }) async =>
      PlacesResult.fromJson(jsonDecode(placesJson));
}

void main() {
  test('načte odpověď /recognize (detekce)', () {
    final r = RecognitionResult.fromJson(jsonDecode(recognizeJson));
    expect(r.name, 'Elektronika');
    expect(r.category.key, 'elektro');
    expect(r.category.hasPlaces, isTrue);
    expect(r.category.color, const Color(0xFFC62828));
    expect(r.box, const Rect.fromLTRB(0.0047, 0.2124, 0.983, 0.6745));
    expect(r.detections.single.box, isNotNull);
  });

  test('načte odpověď /recognize (klasifikace bez rámečků)', () {
    final r = RecognitionResult.fromJson(jsonDecode(classifyJson));
    expect(r.box, isNull);
    expect(r.category.hasPlaces, isFalse);
    expect(r.detections.length, 2);
  });

  test('načte odpověď /places a hezky vypíše vzdálenost', () {
    final p = PlacesResult.fromJson(jsonDecode(placesJson));
    expect(p.places.length, 2);
    expect(p.places[0].title, 'Kontejner');
    expect(p.places[0].distanceText, '186 m');
    expect(p.places[1].title, 'Sběrný dvůr – Eko sběrna');
    expect(p.places[1].distanceText, '1,5 km');
  });

  testWidgets('obrazovka výsledku (bez mapy) se vykreslí', (tester) async {
    final r = RecognitionResult.fromJson(jsonDecode(classifyJson));
    await tester.pumpWidget(MaterialApp(
      home: ResultScreen(
        photo: XFile.fromData(Uint8List.fromList(pngBytes), name: 'x.png'),
        result: r,
        api: ApiService(baseUrl: 'http://localhost:1'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Na fotce: Účtenka'), findsOneWidget);
    expect(find.text('Černá popelnice na směsný odpad (doma)'), findsOneWidget);
    expect(find.text('Nejbližší místa'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('obrazovka výsledku s mapou a seznamem míst', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000); // vysoká obrazovka = vše vidět
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // telefon s vypnutou polohou -> appka použije střed Ostravy
    const geo = MethodChannel('flutter.baseflow.com/geolocator');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(geo, (call) async {
      if (call.method == 'isLocationServiceEnabled') return false;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(geo, null));
    // testy nemají internet -> dlaždice mapy se nestáhnou; tyhle chyby ignorujeme
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception.toString().contains('tile.openstreetmap.org')) return;
      originalOnError?.call(details);
    };
    final r = RecognitionResult.fromJson(jsonDecode(recognizeJson));
    await tester.pumpWidget(MaterialApp(
      home: ResultScreen(
        photo: XFile.fromData(Uint8List.fromList(pngBytes), name: 'x.png'),
        result: r,
        api: FakeApi(),
      ),
    ));
    // v testu není GPS -> appka použije střed Ostravy
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Nejbližší místa'), findsOneWidget);
    expect(find.textContaining('středu Ostravy'), findsOneWidget);
    expect(find.text('Sběrný dvůr – Eko sběrna'), findsOneWidget);
    expect(find.text('Kontejner'), findsOneWidget);
    expect(find.textContaining('Navigovat k nejbližšímu (186 m)'), findsOneWidget);
    expect(find.text('186 m'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));
    expect(find.text('© OpenStreetMap'), findsOneWidget); // povinné uvedení zdroje mapy
    FlutterError.onError = originalOnError;
  });

  testWidgets('úvodní obrazovka: tlačítka a stav serveru', (tester) async {
    SharedPreferences.setMockInitialValues({'api_url': 'http://localhost:1'});
    await tester.pumpWidget(const RecycleAiApp());
    await tester.pumpAndSettle();
    expect(find.text('Vyfotit'), findsOneWidget);
    expect(find.text('Vybrat fotku z galerie'), findsOneWidget);
    expect(find.textContaining('Server je nedostupný'), findsOneWidget); // v testu server neběží
    // spodní menu: Přehled vidí i nepřihlášený (pro své vlastní fotky), ale nastavení ukládání jen přihlášený
    for (final tab in ['Třídit', 'Mapa', 'Přehled', 'SWAP', 'Nastavení']) {
      expect(find.text(tab), findsOneWidget);
    }
    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();
    expect(find.text('Přihlásit se'), findsOneWidget);
    expect(find.text('Ukládat nafocené fotky'), findsNothing);
    expect(find.text('Webový přehled nafocených obalů'), findsNothing);
    expect(find.text('Stáhnout aplikaci'), findsNothing);

    await tester.tap(find.text('SWAP'));
    await tester.pumpAndSettle();
    expect(find.text('Tato část je předmětem jednání. Vývoj je v procesu.'), findsOneWidget);
  });

  testWidgets('přihlášený uživatel vidí Přehled a nastavení ukládání fotek', (tester) async {
    SharedPreferences.setMockInitialValues({'api_url': 'http://localhost:1'});
    final api = FakeApi()..username = 'admin';
    await tester.pumpWidget(RecycleAiApp(api: api));
    await tester.pumpAndSettle();
    expect(find.text('Přehled'), findsOneWidget);
    await tester.tap(find.text('Nastavení'));
    await tester.pumpAndSettle();
    expect(find.text('Přihlášen jako admin'), findsOneWidget);
    expect(find.text('Ukládat nafocené fotky'), findsOneWidget);
    expect(find.text('Webový přehled nafocených obalů'), findsOneWidget);
    expect(find.text('Stáhnout aplikaci'), findsOneWidget);
  });

  test('načte historii uložených nafocených obalů', () {
    const historyJson = '''
    {"items":[{"id":7,"created_at":"2026-12-21T11:30:00+00:00",
      "image_url":"/api/v1/history/7/image","label":"plastic","name":"Plast",
      "confidence":0.91,"model":"waste.pt (classify)",
      "category":{"key":"plast","name":"Plast","bin":"Žlutý kontejner","tip":"Sešlápni PET lahve.","color":"#F5C518","has_places":true},
      "box":null,"detections":[{"label":"plastic","name":"Plast","confidence":0.91,"box":null}],
      "nearest_place":{"id":"node/1","lat":49.83,"lon":18.29,"kind":"container","name":"","address":"Solná 3","opening_hours":"","distance_m":84},
      "user_category":null,"user_note":"PET lahev od vody"}],
     "total":1,"counts":{"plast":1}}
    ''';
    final page = HistoryPage.fromJson(jsonDecode(historyJson));
    expect(page.total, 1);
    expect(page.totalAll, 1);
    expect(page.items.single.id, 7);
    expect(page.items.single.category.tip, 'Sešlápni PET lahve.');
    expect(page.items.single.nearestPlace?.address, 'Solná 3');
    expect(page.items.single.userNote, 'PET lahev od vody');
  });
}
