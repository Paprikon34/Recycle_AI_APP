import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/place.dart';
import '../models/recognition_result.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../widgets/places.dart';

/// Sekce Mapa: vybereš druh odpadu a uvidíš nejbližší místa, kam ho odnést.
class MapScreen extends StatefulWidget {
  final ApiService api;
  final LocationService location;

  MapScreen({super.key, required this.api, LocationService? location})
      : location = location ?? LocationService();

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  List<WasteCategory>? _categories;
  WasteCategory? _selected;
  LatLng? _me;
  bool _usingFallback = false;
  PlacesResult? _places;
  String? _error;
  bool _loadingPlaces = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() => _error = null);
    try {
      final cats = (await widget.api.categories()).where((c) => c.hasPlaces).toList();
      final pos = await widget.location.current();
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _selected = cats.isEmpty ? null : cats.first;
        _me = pos ?? LocationService.fallback;
        _usingFallback = pos == null;
      });
      await _loadPlaces();
    } catch (_) {
      if (mounted) setState(() => _error = 'Server neodpovídá. Zkontroluj připojení nebo adresu v Nastavení.');
    }
  }

  Future<void> _loadPlaces() async {
    final cat = _selected, me = _me;
    if (cat == null || me == null) return;
    setState(() => _loadingPlaces = true);
    try {
      final res = await widget.api.nearestPlaces(
          category: cat.key, lat: me.latitude, lon: me.longitude, limit: 20);
      if (mounted && _selected == cat) setState(() => _places = res);
    } catch (_) {
      if (mounted) setState(() => _error = 'Místa se nepodařilo načíst. Zkontroluj připojení.');
    } finally {
      if (mounted) setState(() => _loadingPlaces = false);
    }
  }

  void _select(WasteCategory c) {
    if (c.key == _selected?.key) return;
    setState(() {
      _selected = c;
      _places = null;
    });
    _loadPlaces();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Text('Mapa', style: theme.textTheme.displaySmall),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_error!, style: TextStyle(color: scheme.error)),
                  TextButton(onPressed: _init, child: const Text('Zkusit znovu')),
                ],
              ),
            )
          else if (_categories == null)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else ...[
            _CategoryPicker(
              categories: _categories!,
              selected: _selected,
              onSelected: _select,
            ),
            const SizedBox(height: 12),
            if (_usingFallback)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Polohu se nepodařilo zjistit, vzdálenosti jsou od středu Ostravy.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            Expanded(child: _content(context)),
          ],
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final data = _places, me = _me, cat = _selected;
    if (data == null || me == null || cat == null || _loadingPlaces) {
      return const Center(child: CircularProgressIndicator());
    }
    if (data.places.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text('Pro ${cat.name.toLowerCase()} jsme v okolí žádné místo nenašli.',
            style: theme.textTheme.bodyLarge),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.36,
              child: PlacesMap(
                me: me,
                places: data.places,
                color: cat.color,
                fitNearest: 3,
                onPlaceTap: (p) => navigateTo(context, p),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: data.places.length,
            separatorBuilder: (_, __) => Divider(indent: 66, color: scheme.outline),
            itemBuilder: (_, i) => PlaceRow(place: data.places[i], color: cat.color),
          ),
        ),
      ],
    );
  }
}

/// Vodorovný výběr druhu odpadu; barevná tečka = barva kontejneru.
class _CategoryPicker extends StatelessWidget {
  final List<WasteCategory> categories;
  final WasteCategory? selected;
  final ValueChanged<WasteCategory> onSelected;

  const _CategoryPicker({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final c = categories[i];
          final isSel = c.key == selected?.key;
          return ChoiceChip(
            selected: isSel,
            showCheckmark: false,
            onSelected: (_) => onSelected(c),
            avatar: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: c.color,
                shape: BoxShape.circle,
                border: Border.all(color: scheme.outline),
              ),
            ),
            label: Text(c.name),
            selectedColor: scheme.onSurface,
            labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: isSel ? scheme.surface : scheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          );
        },
      ),
    );
  }
}
