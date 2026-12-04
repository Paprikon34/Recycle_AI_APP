
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../models/place.dart';
import '../models/recognition_result.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets/places.dart';

/// Výsledek: horní část má barvu kontejneru, kam věc patří; pod ní mapa
/// a seznam nejbližších míst.
class ResultScreen extends StatefulWidget {
  final XFile photo;
  final RecognitionResult result;
  final ApiService api;
  final LocationService location;

  ResultScreen({
    super.key,
    required this.photo,
    required this.result,
    required this.api,
    LocationService? location,
  }) : location = location ?? LocationService();

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late final Future<Uint8List> _photoBytes = widget.photo.readAsBytes();

  LatLng? _me;
  bool _usingFallback = false;
  PlacesResult? _places;
  String? _placesError;

  @override
  void initState() {
    super.initState();
    if (widget.result.category.hasPlaces) _loadPlaces();
  }

  Future<void> _loadPlaces() async {
    setState(() => _placesError = null);
    final pos = await widget.location.current();
    final me = pos ?? LocationService.fallback;
    if (!mounted) return;
    setState(() {
      _me = me;
      _usingFallback = pos == null;
    });
    try {
      final res = await widget.api.nearestPlaces(
        category: widget.result.category.key,
        lat: me.latitude,
        lon: me.longitude,
      );
      if (mounted) setState(() => _places = res);
    } catch (e) {
      if (mounted) {
        setState(() => _placesError =
            e is ApiException ? e.message : 'Místa se nepodařilo načíst. Zkontroluj připojení.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.result.category;
    final fg = onColor(cat.color);
    final nearest = _places?.places.isNotEmpty == true ? _places!.places.first : null;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: fg,
        systemOverlayStyle:
            fg == Colors.white ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Header(result: widget.result, photoBytes: _photoBytes),
          const SizedBox(height: 24),
          if (cat.hasPlaces) ..._placesSection(context) else _noPlacesNeeded(context),
          const SizedBox(height: 24),
        ],
      ),
      bottomNavigationBar: nearest == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: FilledButton.icon(
                onPressed: () => navigateTo(context, nearest),
                icon: const Icon(Icons.directions_walk),
                label: Text('Navigovat k nejbližšímu (${nearest.distanceText})'),
              ),
            ),
    );
  }

  Widget _noPlacesNeeded(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Text(
        'Na mapě nic hledat nemusíš, stačí popelnice u domu.',
        style: theme.textTheme.bodyLarge,
      ),
    );
  }

  List<Widget> _placesSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = widget.result.category.color;
    final title = Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Text('Nejbližší místa', style: theme.textTheme.headlineSmall),
    );

    if (_placesError != null) {
      return [
        title,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(_placesError!, style: TextStyle(color: scheme.error)),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton(onPressed: _loadPlaces, child: const Text('Zkusit znovu')),
          ),
        ),
      ];
    }
    final me = _me;
    final data = _places;
    if (me == null || data == null) {
      return [
        title,
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (data.places.isEmpty) {
      return [
        title,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text('V okolí jsme žádné místo nenašli.', style: theme.textTheme.bodyLarge),
        ),
      ];
    }

    final notes = [
      if (_usingFallback) 'Polohu se nepodařilo zjistit, vzdálenosti jsou od středu Ostravy.',
      if (data.places.first.distanceM > 30000) 'Místa máme zatím jen pro Ostravu.',
    ];
    return [
      title,
      for (final n in notes)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(n, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 240,
            child: PlacesMap(
              me: me,
              places: data.places,
              color: color,
              onPlaceTap: (p) => navigateTo(context, p),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < data.places.length; i++) ...[
                if (i > 0) const Divider(indent: 66),
                PlaceRow(place: data.places[i], color: color),
              ],
            ],
          ),
        ),
      ),
    ];
  }
}

/// Horní část v barvě kontejneru: kategorie, kam s tím, fotka a co na ní AI poznala.
class _Header extends StatelessWidget {
  final RecognitionResult result;
  final Future<Uint8List> photoBytes;

  const _Header({required this.result, required this.photoBytes});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = result.category;
    final fg = onColor(cat.color);
    final others = <String>{
      for (final d in result.detections)
        if (d.label != result.label) d.name,
    }.take(2).toList();

    return Container(
      decoration: BoxDecoration(
        color: cat.color,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      padding: EdgeInsets.fromLTRB(
          20, MediaQuery.paddingOf(context).top + kToolbarHeight, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(cat.name, style: theme.textTheme.displaySmall?.copyWith(color: fg)),
          const SizedBox(height: 4),
          Text(cat.bin, style: theme.textTheme.titleLarge?.copyWith(color: fg)),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.12),
              child: FutureBuilder<Uint8List>(
                future: photoBytes,
                builder: (_, snap) => snap.hasData
                    ? _PhotoWithBoxes(
                        bytes: snap.data!,
                        detections: result.detections,
                        highlight: cat.color,
                      )
                    : const SizedBox(height: 200),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Na fotce: ${result.name}',
            style: theme.textTheme.titleMedium?.copyWith(color: fg),
          ),
          Text(
            'Jistota rozpoznání ${(result.confidence * 100).round()} %',
            style: theme.textTheme.bodyMedium?.copyWith(color: fg.withValues(alpha: 0.8)),
          ),
          if (others.isNotEmpty)
            Text(
              'Může to být i: ${others.join(', ')}',
              style: theme.textTheme.bodyMedium?.copyWith(color: fg.withValues(alpha: 0.8)),
            ),
        ],
      ),
    );
  }
}

/// Fotka v přirozeném poměru stran + rámečky detekcí přes ni.
class _PhotoWithBoxes extends StatelessWidget {
  final Uint8List bytes;
  final List<Detection> detections;
  final Color highlight;

  const _PhotoWithBoxes({
    required this.bytes,
    required this.detections,
    required this.highlight,
  });

  @override
  Widget build(BuildContext context) {
    // Stack má přesně velikost obrázku, takže rámečky (0–1) sedí na fotku.
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 300),
        child: Stack(
          children: [
            Image.memory(bytes, semanticLabel: 'Vyfocená věc'),
            Positioned.fill(
              child: CustomPaint(
                painter: _BoxPainter(detections: detections, highlight: highlight),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BoxPainter extends CustomPainter {
  final List<Detection> detections;
  final Color highlight;

  _BoxPainter({required this.detections, required this.highlight});

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = detections.length - 1; i >= 0; i--) {
      final d = detections[i];
      final b = d.box;
      if (b == null) continue;
      final isTop = i == 0;
      // hlavní věc bíle s obrysem (na barevném podkladu ji musí být vidět), ostatní slaběji
      final color = isTop ? Colors.white : Colors.white60;
      final rect = Rect.fromLTRB(
        b.left * size.width,
        b.top * size.height,
        b.right * size.width,
        b.bottom * size.height,
      );
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));
      if (isTop) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..color = Colors.black26,
        );
      }
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isTop ? 3 : 1.5
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_BoxPainter old) =>
      old.detections != detections || old.highlight != highlight;
}
