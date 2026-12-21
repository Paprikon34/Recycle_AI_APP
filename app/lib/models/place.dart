/// Jedno místo z GET /api/v1/places (viz server/app/main.py).
class Place {
  final String id;
  final double lat;
  final double lon;

  /// container / centre (sběrný dvůr) / pharmacy
  final String kind;
  final String name;
  final String address;
  final String openingHours;
  final int distanceM;

  Place({
    required this.id,
    required this.lat,
    required this.lon,
    required this.kind,
    required this.name,
    required this.address,
    required this.openingHours,
    required this.distanceM,
  });

  factory Place.fromJson(Map<String, dynamic> json) => Place(
        id: json['id'] as String,
        lat: (json['lat'] as num).toDouble(),
        lon: (json['lon'] as num).toDouble(),
        kind: json['kind'] as String,
        name: json['name'] as String? ?? '',
        address: json['address'] as String? ?? '',
        openingHours: json['opening_hours'] as String? ?? '',
        distanceM: (json['distance_m'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'lat': lat,
        'lon': lon,
        'kind': kind,
        'name': name,
        'address': address,
        'opening_hours': openingHours,
        'distance_m': distanceM,
      };

  String get kindName => switch (kind) {
        'centre' => 'Sběrný dvůr',
        'pharmacy' => 'Lékárna',
        _ => 'Kontejner',
      };

  /// Otevírací doba česky: "Mo-Fr 08:00-18:00; Sa 08:00-12:00" -> "Po–Pá 8:00–18:00, So 8:00–12:00".
  String get openingHoursText {
    const days = {
      'Mo': 'Po', 'Tu': 'Út', 'We': 'St', 'Th': 'Čt', 'Fr': 'Pá', 'Sa': 'So', 'Su': 'Ne',
      'PH': 'svátky',
    };
    if (openingHours.trim() == '24/7') return 'nonstop';
    var t = openingHours;
    days.forEach((en, cz) => t = t.replaceAll(RegExp('\\b$en\\b'), cz));
    t = t.replaceAllMapped(RegExp(r'\b0(\d):'), (m) => '${m[1]}:'); // 08:00 -> 8:00
    return t.replaceAll('off', 'zavřeno').replaceAll(';', ',').replaceAll('-', '–');
  }

  /// Nadpis do seznamu, např. "Sběrný dvůr – Eko sběrna".
  String get title => name.isEmpty ? kindName : '$kindName – $name';

  String get distanceText => distanceM < 1000
      ? '$distanceM m'
      : '${(distanceM / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

class PlacesResult {
  final List<Place> places;

  /// Povinné uvedení zdroje dat (OpenStreetMap).
  final String source;

  PlacesResult({required this.places, required this.source});

  factory PlacesResult.fromJson(Map<String, dynamic> json) => PlacesResult(
        places: (json['places'] as List<dynamic>)
            .map((p) => Place.fromJson(p as Map<String, dynamic>))
            .toList(),
        source: json['source'] as String? ?? '',
      );
}
