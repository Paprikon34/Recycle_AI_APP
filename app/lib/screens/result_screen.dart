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

/// Výsledek: horní část má barvu kontejneru, kam věc patří; pod ní návrh/uložení,
/// mapa a seznam nejbližších míst.
class ResultScreen extends StatefulWidget {
  final XFile photo;
  final RecognitionResult result;
  final ApiService api;
  final LocationService location;
  final VoidCallback? onSaved;

  ResultScreen({
    super.key,
    required this.photo,
    required this.result,
    required this.api,
    LocationService? location,
    this.onSaved,
  }) : location = location ?? LocationService();

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late final Future<Uint8List> _photoBytes = widget.photo.readAsBytes();
  late int? _scanId = widget.result.scanId;

  LatLng? _me;
  bool _usingFallback = false;
  PlacesResult? _places;
  String? _placesError;

  List<WasteCategory> _allCategories = const [];
  String? _suggestedCategory;
  final _noteCtrl = TextEditingController();
  bool _saving = false;
  bool _noteSaved = false;
  bool _markingNotWaste = false;
  bool _markedNotWaste = false;

  @override
  void initState() {
    super.initState();
    if (widget.result.category.hasPlaces) _loadPlaces();
    if (widget.api.isLoggedIn || _scanId != null) _loadCategories();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await widget.api.categories();
      if (mounted) setState(() => _allCategories = cats);
    } catch (_) {
      // nepovinné – když server neodpoví, formulář funguje i bez seznamu kategorií
    }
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
      if (!mounted) return;
      setState(() => _places = res);
      // Pokud byl sken uložen na serveru, doplníme k němu navržené nejbližší místo.
      if (res.places.isNotEmpty) {
        if (widget.result.placeToken != null) {
          try {
            await widget.api.attachPlaceWithToken(widget.result.placeToken!, res.places.first);
            widget.onSaved?.call();
          } catch (_) {}
        } else if (widget.api.isLoggedIn && _scanId != null) {
          try {
            await widget.api.updateHistory(_scanId!, nearestPlace: res.places.first);
            widget.onSaved?.call();
          } catch (_) {}
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _placesError =
            e is ApiException ? e.message : 'Místa se nepodařilo načíst. Zkontroluj připojení.');
      }
    }
  }

  Future<void> _saveOrUpdate() async {
    setState(() => _saving = true);
    final nearest = _places?.places.isNotEmpty == true ? _places!.places.first : null;
    try {
      if (_scanId == null) {
        final saved = await widget.api.saveHistory(
          photo: widget.photo,
          result: widget.result,
          nearestPlace: nearest,
          userCategory: _suggestedCategory,
          userNote: _noteCtrl.text,
        );
        if (!mounted) return;
        setState(() {
          _scanId = saved.id;
          _noteSaved = true;
        });
        widget.onSaved?.call();
        _snack('Obal a návrh byly uloženy do přehledu.');
      } else {
        await widget.api.updateHistory(
          _scanId!,
          nearestPlace: nearest,
          userCategory: _suggestedCategory,
          userNote: _noteCtrl.text,
          includeUserCategory: true,
          includeUserNote: true,
        );
        if (!mounted) return;
        setState(() => _noteSaved = true);
        widget.onSaved?.call();
        _snack('Návrh a poznámka byly uloženy do přehledu.');
      }
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Nepodařilo se uložit záznam na server.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _markAsNotWaste() async {
    if (_markingNotWaste) return;
    setState(() => _markingNotWaste = true);
    try {
      var id = _scanId;
      if (id == null) {
        final nearest = _places?.places.isNotEmpty == true ? _places!.places.first : null;
        final saved = await widget.api.saveHistory(
          photo: widget.photo,
          result: widget.result,
          nearestPlace: nearest,
          userNote: 'Označeno jako není odpad',
        );
        id = saved.id;
        if (mounted) setState(() => _scanId = id);
      }
      await widget.api.approveVitExample(id, 'not_waste');
      if (!mounted) return;
      setState(() => _markedNotWaste = true);
      widget.onSaved?.call();
      _snack('Uloženo – model ViT se naučil, že tohle není odpad.');
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Nepodařilo se uložit příklad „Není odpad“.');
    } finally {
      if (mounted) setState(() => _markingNotWaste = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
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
          const SizedBox(height: 20),
          if (cat.tip.isNotEmpty) ...[
            _TipCard(cat: cat),
            const SizedBox(height: 16),
          ],
          if (cat.hasPlaces) ..._placesSection(context) else _noPlacesNeeded(context),
          if (widget.api.isLoggedIn || _scanId != null) ...[
            const SizedBox(height: 20),
            _SaveAndFeedbackCard(
              saved: _scanId != null,
              noteSaved: _noteSaved,
              saving: _saving,
              categories: _allCategories,
              selectedCategory: _suggestedCategory,
              noteController: _noteCtrl,
              onCategoryChanged: (v) => setState(() {
                _suggestedCategory = v;
                _noteSaved = false;
              }),
              onNoteChanged: (_) {
                if (_noteSaved) setState(() => _noteSaved = false);
              },
              onSave: _saveOrUpdate,
              showNotWaste: widget.api.isLoggedIn,
              markingNotWaste: _markingNotWaste,
              markedNotWaste: _markedNotWaste,
              onMarkNotWaste: _markAsNotWaste,
            ),
          ],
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
      if (data.places.first.distanceM > 30000) 'Místa máme zatím pro Moravskoslezský kraj.',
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

/// Praktická rada, jak a kam odpad vyhodit.
class _TipCard extends StatelessWidget {
  final WasteCategory cat;

  const _TipCard({required this.cat});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: cat.color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.info_outline, color: scheme.onSurface, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Kam a jak vyhodit', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(cat.tip, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Karta pro uložení nafoceného obalu a případné doplnění návrhu či poznámky.
class _SaveAndFeedbackCard extends StatelessWidget {
  final bool saved;
  final bool noteSaved;
  final bool saving;
  final List<WasteCategory> categories;
  final String? selectedCategory;
  final TextEditingController noteController;
  final ValueChanged<String?> onCategoryChanged;
  final ValueChanged<String> onNoteChanged;
  final VoidCallback onSave;
  final bool showNotWaste;
  final bool markingNotWaste;
  final bool markedNotWaste;
  final VoidCallback? onMarkNotWaste;

  const _SaveAndFeedbackCard({
    required this.saved,
    required this.noteSaved,
    required this.saving,
    required this.categories,
    required this.selectedCategory,
    required this.noteController,
    required this.onCategoryChanged,
    required this.onNoteChanged,
    required this.onSave,
    this.showNotWaste = false,
    this.markingNotWaste = false,
    this.markedNotWaste = false,
    this.onMarkNotWaste,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    saved ? Icons.check_circle : Icons.bookmark_add_outlined,
                    color: saved ? const Color(0xFF2E9D5B) : scheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      saved ? 'Uloženo v přehledu' : 'Uložit obal do přehledu',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                saved
                    ? 'Fotka a rozhodnutí programu jsou uložené. Můžeš přidat poznámku nebo navrhnout jiný kontejner.'
                    : 'Ulož fotku obalu spolu s rozhodnutím AI, aby bylo vidět, jak program třídil.',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (categories.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: selectedCategory,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Návrh jiného kontejneru (nepovinné)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Souhlasím s rozhodnutím AI'),
                    ),
                    for (final c in categories)
                      DropdownMenuItem<String?>(
                        value: c.key,
                        child: Text('${c.name} – ${c.bin}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: saving ? null : onCategoryChanged,
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                onChanged: onNoteChanged,
                maxLines: 2,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: 'Poznámka / informace k obalu (nepovinné)',
                  hintText: 'Např. obal od jogurtu, kombinovaný materiál…',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: saving ? null : onSave,
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(saved ? Icons.edit_note : Icons.save_outlined),
                label: Text(
                  saved
                      ? (noteSaved ? 'Návrh uložen ✓' : 'Uložit poznámku / návrh')
                      : 'Uložit do přehledu',
                ),
              ),
              if (showNotWaste && onMarkNotWaste != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
                  ),
                  onPressed: (markingNotWaste || markedNotWaste) ? null : onMarkNotWaste,
                  icon: markingNotWaste
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(markedNotWaste ? Icons.check_circle_outline : Icons.block),
                  label: Text(
                    markedNotWaste
                        ? 'Označeno jako „Není odpad“ ✓'
                        : 'Není odpad (doučit ViT)',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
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
            'Jistota rozpoznání ${(result.confidence * 100).round()} % · '
            '${result.model.toLowerCase().contains('vit') || result.model.toLowerCase().contains('siglip') ? 'Model: ViT' : 'Model: YOLO'}',
            style: theme.textTheme.bodyMedium?.copyWith(color: fg.withValues(alpha: 0.85)),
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
