import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/place.dart';
import '../theme.dart';

/// Otevře pěší navigaci k místu v mapové appce telefonu.
Future<void> navigateTo(BuildContext context, Place p) async {
  final url = Uri.parse('https://www.google.com/maps/dir/?api=1'
      '&travelmode=walking&destination=${p.lat},${p.lon}');
  final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Navigaci se nepodařilo otevřít.')));
  }
}

IconData placeIcon(String kind) => switch (kind) {
      'centre' => Icons.warehouse_outlined,
      'pharmacy' => Icons.local_pharmacy_outlined,
      _ => Icons.delete_outline,
    };

/// Zobrazí detail kontejneru / sběrného dvora s přesným místem a tlačítkem Navigovat.
Future<void> showPlaceDetailSheet(BuildContext context, Place place, Color color) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(placeIcon(place.kind), color: scheme.onSurface),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(place.title, style: theme.textTheme.titleMedium),
                      Text(
                        place.distanceText,
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (place.address.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.place_outlined, size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(child: Text(place.address, style: theme.textTheme.bodyLarge)),
                ],
              ),
            ],
            if (place.openingHours.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.schedule, size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Otevřeno ${place.openingHoursText}', style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                navigateTo(context, place);
              },
              icon: const Icon(Icons.directions_walk),
              label: Text('Navigovat (${place.distanceText})'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Mapa: modrá tečka = já, špendlíky v barvě kontejneru = místa.
class PlacesMap extends StatelessWidget {
  final LatLng me;
  final List<Place> places;
  final Color color;

  /// Kolik nejbližších míst má být při otevření vidět.
  final int fitNearest;
  final ValueChanged<Place>? onPlaceTap;
  final ValueChanged<LatLng>? onMapTap;

  const PlacesMap({
    super.key,
    required this.me,
    required this.places,
    required this.color,
    this.fitNearest = 2,
    this.onPlaceTap,
    this.onMapTap,
  });

  @override
  Widget build(BuildContext context) {
    final points = [for (final p in places) LatLng(p.lat, p.lon)];
    return FlutterMap(
      // nová data = nová mapa zaměřená na ně
      key: ValueKey(Object.hashAll([me, ...points])),
      options: MapOptions(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
        onTap: onMapTap == null ? null : (_, point) => onMapTap!(point),
        initialCameraFit: CameraFit.coordinates(
          coordinates: [me, ...points.take(fitNearest)],
          padding: const EdgeInsets.all(44),
          maxZoom: 17,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'cz.recycleai.recycle_ai',
        ),
        MarkerLayer(markers: [
          for (final p in places)
            Marker(
              point: LatLng(p.lat, p.lon),
              width: 44,
              height: 44,
              child: Semantics(
                label: '${p.title}, ${p.distanceText}',
                button: onPlaceTap != null,
                child: GestureDetector(
                  onTap: onPlaceTap == null ? null : () => onPlaceTap!(p),
                  child: _Pin(color: color, icon: placeIcon(p.kind)),
                ),
              ),
            ),
          Marker(
            point: me,
            width: 22,
            height: 22,
            child: Semantics(
              label: 'Tvoje poloha',
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF2F6FE4),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(blurRadius: 6, color: Color(0x40000000))],
                ),
              ),
            ),
          ),
        ]),
        // povinné uvedení zdroje mapy (licence OpenStreetMap)
        Align(
          alignment: Alignment.bottomRight,
          child: Container(
            margin: const EdgeInsets.only(right: 12, bottom: 8), // mimo zaoblený roh
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(4),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: const Text(
              '© OpenStreetMap',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: 10, color: Colors.black87),
            ),
          ),
        ),
      ],
    );
  }
}

/// Kulatý špendlík v barvě kontejneru s ikonou typu místa.
class _Pin extends StatelessWidget {
  final Color color;
  final IconData icon;

  const _Pin({required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Color(0x55000000))],
        ),
        child: Icon(icon, size: 17, color: onColor(color)),
      ),
    );
  }
}

/// Řádek seznamu: co to je a kde, vpravo vzdálenost. Klepnutí = navigace.
class PlaceRow extends StatelessWidget {
  final Place place;
  final Color color;

  const PlaceRow({super.key, required this.place, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final distance = Text(
      place.distanceText,
      style: theme.textTheme.titleMedium?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    // Při velkém písmu se vzdálenost vpravo nevejde -> dáme ji pod název.
    final largeText = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Semantics(
      button: true,
      hint: 'Otevře navigaci',
      child: InkWell(
        onTap: () => navigateTo(context, place),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                if (!largeText) ...[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(placeIcon(place.kind), size: 20, color: theme.colorScheme.onSurface),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(place.title, style: theme.textTheme.titleMedium),
                      if (largeText) distance,
                      if (place.address.isNotEmpty)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2, right: 4),
                              child: Icon(Icons.place_outlined, size: 15, color: muted),
                            ),
                            Expanded(
                              child: Text(
                                place.address,
                                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                              ),
                            ),
                          ],
                        ),
                      if (place.openingHours.isNotEmpty)
                        Text(
                          'Otevřeno ${place.openingHoursText}',
                          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                        ),
                    ],
                  ),
                ),
                if (!largeText) ...[const SizedBox(width: 12), distance],
                Icon(Icons.chevron_right, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
