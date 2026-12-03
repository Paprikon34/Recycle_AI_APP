/// Nastavení appky.
///
/// Adresa serveru s AI modelem. Dá se přepsat při spuštění:
///   flutter run --dart-define=API_URL=http://192.168.1.50:8000
///
/// Tipy pro vývoj:
///  - Android emulátor: http://10.0.2.2:8000 (= localhost počítače)
///  - iOS simulátor:    http://localhost:8000
///  - Skutečný telefon: IP adresa počítače v Wi-Fi síti, např. http://192.168.1.50:8000
class AppConfig {
  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  static const Duration requestTimeout = Duration(seconds: 30);
}
