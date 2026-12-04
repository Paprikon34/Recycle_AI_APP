import 'package:flutter/foundation.dart' show kIsWeb;

/// Nastavení appky.
///
/// Výchozí adresa serveru s AI. Dá se:
///  - přepsat při spuštění: flutter run --dart-define=API_URL=http://192.168.1.50:8000
///  - změnit přímo v appce (ikona ozubeného kola), uloží se do telefonu.
///
/// Tipy pro vývoj:
///  - Android emulátor: http://10.0.2.2:8000 (= localhost počítače)
///  - iOS simulátor:    http://localhost:8000
///  - Skutečný telefon: IP adresa počítače v Wi-Fi síti, např. http://192.168.1.50:8000
///  - Náhled v prohlížeči (server/…/app): server, ze kterého se stránka načetla.
class AppConfig {
  static const String _apiUrl = String.fromEnvironment('API_URL');

  static String get defaultApiUrl {
    if (_apiUrl.isNotEmpty) return _apiUrl;
    if (kIsWeb) return Uri.base.origin;
    return 'http://10.0.2.2:8000';
  }

  static const Duration requestTimeout = Duration(seconds: 30);
}
