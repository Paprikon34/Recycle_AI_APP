import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Poloha zařízení. Když ji nedostaneme (vypnutá GPS, zamítnuté oprávnění),
/// vrátí null a appka použije střed Ostravy.
class LocationService {
  /// Střed Ostravy – výchozí poloha, když uživatel nepovolí GPS.
  static const fallback = LatLng(49.8356, 18.2923);

  Future<LatLng?> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      return null;
    }
  }
}
