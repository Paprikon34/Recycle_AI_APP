import 'package:flutter/material.dart';

import '../models/recognition_result.dart';
import '../models/scan_record.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/places.dart';

/// Sekce Přehled: galerie uložených nafocených obalů a toho, jak AI rozhodla.
class HistoryScreen extends StatefulWidget {
  final ApiService api;

  const HistoryScreen({super.key, required this.api});

  @override
  State<HistoryScreen> createState() => HistoryScreenState();
}

class HistoryScreenState extends State<HistoryScreen> {
  List<WasteCategory> _categories = const [];
  List<WasteLabel> _labels = const [];
  String? _selectedCategory;
  HistoryPage? _page;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        if (_categories.isEmpty) widget.api.categories() else Future.value(_categories),
        if (_labels.isEmpty) widget.api.labels() else Future.value(_labels),
        widget.api.history(category: _selectedCategory, limit: 100),
      ]);
      if (!mounted) return;
      setState(() {
        _categories = results[0] as List<WasteCategory>;
        _labels = results[1] as List<WasteLabel>;
        _page = results[2] as HistoryPage;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Nepodařilo se načíst přehled ze serveru. Zkontroluj připojení.';
        });
      }
    }
  }

  void _selectCategory(String? key) {
    if (_selectedCategory == key) return;
    setState(() => _selectedCategory = key);
    reload();
  }

  Future<void> _openDetail(ScanRecord item) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ScanDetailSheet(
        api: widget.api,
        item: item,
        categories: _categories,
        labels: _labels,
      ),
    );
    if (changed == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final page = _page;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Přehled', style: theme.textTheme.displaySmall),
                      if (page != null)
                        Text(
                          page.isAllUsers
                              ? (page.totalAll == 0
                                  ? 'Všichni uživatelé (${widget.api.username}) · zatím bez fotek'
                                  : 'Všichni uživatelé (${widget.api.username}) · celkem ${page.totalAll}'
                                      '${page.vitExamplesCount > 0 ? ' · ViT doučen: ${page.vitExamplesCount}' : ''}')
                              : (page.totalAll == 0
                                  ? 'Zatím jsi nic nevyfotil'
                                  : 'Tvé nafocené obaly: ${page.totalAll}'),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Obnovit',
                  onPressed: _loading ? null : reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          if (page != null && page.totalAll > 0) ...[
            _CategoryFilterBar(
              categories: _categories,
              counts: page.counts,
              totalAll: page.totalAll,
              selected: _selectedCategory,
              onSelected: _selectCategory,
            ),
            const SizedBox(height: 8),
          ],
          Expanded(child: _body(context)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_error!, style: TextStyle(color: scheme.error)),
            TextButton(onPressed: reload, child: const Text('Zkusit znovu')),
          ],
        ),
      );
    }
    if (_loading && _page == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final items = _page?.items ?? const [];
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.photo_library_outlined, size: 48, color: scheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text('Zatím tu nic není', style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                _page?.isAllUsers == true
                    ? 'Zatím nejsou uložené žádné fotky od uživatelů.'
                    : 'Vyfoť obal v sekci Třídit. Tady uvidíš své vlastní nafocené fotky, '
                        'jak AI rozhodla a kam odpad patří.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final item = items[i];
          return Dismissible(
            key: ValueKey('scan-${item.id}'),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: scheme.error,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.delete_outline, color: scheme.onError),
                  const SizedBox(width: 6),
                  Text(
                    'Smazat',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onError,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            confirmDismiss: (_) => _confirmAndDelete(item),
            onDismissed: (_) => _onItemDismissed(item),
            child: _ScanCard(
              api: widget.api,
              item: item,
              onTap: () => _openDetail(item),
            ),
          );
        },
      ),
    );
  }

  Future<bool> _confirmAndDelete(ScanRecord item) async {
    if (item.vitApproved) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Smazat doučenou fotku?'),
          content: const Text(
            'Tahle fotka slouží pro doučení modelu ViT. Jejím smazáním ji model zapomene.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Zrušit'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Smazat'),
            ),
          ],
        ),
      );
      if (ok != true) return false;
    }
    try {
      await widget.api.deleteHistory(item.id);
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nepodařilo se záznam smazat.')),
        );
      }
      return false;
    }
  }

  void _onItemDismissed(ScanRecord item) {
    final page = _page;
    if (page != null) {
      final nextItems = page.items.where((e) => e.id != item.id).toList();
      final nextCounts = Map<String, int>.from(page.counts);
      final cur = nextCounts[item.category.key] ?? 0;
      if (cur <= 1) {
        nextCounts.remove(item.category.key);
      } else {
        nextCounts[item.category.key] = cur - 1;
      }
      setState(() {
        _page = HistoryPage(
          items: nextItems,
          total: (page.total - 1).clamp(0, page.total),
          counts: nextCounts,
          scope: page.scope,
          vitExamplesCount: item.vitApproved
              ? (page.vitExamplesCount - 1).clamp(0, page.vitExamplesCount)
              : page.vitExamplesCount,
        );
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Záznam byl smazán.')),
    );
    reload();
  }
}

class _CategoryFilterBar extends StatelessWidget {
  final List<WasteCategory> categories;
  final Map<String, int> counts;
  final int totalAll;
  final String? selected;
  final ValueChanged<String?> onSelected;

  const _CategoryFilterBar({
    required this.categories,
    required this.counts,
    required this.totalAll,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visible = categories
        .where((c) => (counts[c.key] ?? 0) > 0 || c.key == selected)
        .toList();
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          ChoiceChip(
            selected: selected == null,
            showCheckmark: false,
            onSelected: (_) => onSelected(null),
            label: Text('Vše ($totalAll)'),
            selectedColor: scheme.onSurface,
            labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected == null ? scheme.surface : scheme.onSurface,
                ),
          ),
          for (final c in visible) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              selected: selected == c.key,
              showCheckmark: false,
              onSelected: (_) => onSelected(c.key),
              avatar: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: c.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.outline),
                ),
              ),
              label: Text('${c.name} (${counts[c.key] ?? 0})'),
              selectedColor: scheme.onSurface,
              labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected == c.key ? scheme.surface : scheme.onSurface,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ScanCard extends StatelessWidget {
  final ApiService api;
  final ScanRecord item;
  final VoidCallback onTap;

  const _ScanCard({required this.api, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cat = item.category;
    final fg = onColor(cat.color);
    final pct = (item.confidence * 100).round();

    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Image.network(
                    api.resolveUrl(item.imageUrl),
                    headers: api.authHeaders,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => ColoredBox(
                      color: scheme.outline.withValues(alpha: 0.2),
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: cat.color,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${cat.name} · $pct %',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _formatDate(item.createdAt),
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(item.name, style: theme.textTheme.titleMedium),
                        ),
                        const SizedBox(width: 6),
                        _ModelBadge(model: item.model),
                      ],
                    ),
                    Text(
                      'Kam hodit: ${cat.bin}',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (item.nearestPlace != null)
                      Text(
                        'Nejbližší: ${item.nearestPlace!.title}'
                        '${item.nearestPlace!.address.isNotEmpty ? ' · ${item.nearestPlace!.address}' : ''}'
                        ' (${item.nearestPlace!.distanceText})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    if (item.vitApproved)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          item.vitLabel == 'not_waste'
                              ? '🚫 Doučeno pro ViT: Není odpad'
                              : '🎓 Doučeno pro ViT: ${item.vitLabelName ?? item.vitLabel ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: item.vitLabel == 'not_waste'
                                ? scheme.error
                                : const Color(0xFF17633F),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (item.userCategory != null || (item.userNote?.isNotEmpty ?? false))
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          [
                            if (item.userCategory != null)
                              'Návrh: ${item.userCategory!.name}',
                            if (item.userNote != null && item.userNote!.isNotEmpty)
                              item.userNote!,
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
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

class _ScanDetailSheet extends StatefulWidget {
  final ApiService api;
  final ScanRecord item;
  final List<WasteCategory> categories;
  final List<WasteLabel> labels;

  const _ScanDetailSheet({
    required this.api,
    required this.item,
    required this.categories,
    required this.labels,
  });

  @override
  State<_ScanDetailSheet> createState() => _ScanDetailSheetState();
}

class _ScanDetailSheetState extends State<_ScanDetailSheet> {
  late String? _userCategory = widget.item.userCategory?.key;
  late final _noteCtrl = TextEditingController(text: widget.item.userNote ?? '');
  late String _vitLabel = _initialVitLabel();
  late bool _vitApproved = widget.item.vitApproved;
  bool _busy = false;
  bool _busyVit = false;

  String _initialVitLabel() {
    final existing = widget.item.vitLabel;
    if (existing != null && widget.labels.any((l) => l.key == existing)) {
      return existing;
    }
    final uc = widget.item.userCategory?.key;
    if (uc != null) {
      for (final l in widget.labels) {
        if (l.categoryKey == uc) return l.key;
      }
    }
    if (widget.labels.any((l) => l.key == widget.item.label)) {
      return widget.item.label;
    }
    return widget.labels.isNotEmpty ? widget.labels.first.key : widget.item.label;
  }

  Future<void> _approveVit([String? overrideLabel]) async {
    final targetLabel = overrideLabel ?? _vitLabel;
    setState(() => _busyVit = true);
    try {
      await widget.api.approveVitExample(widget.item.id, targetLabel);
      if (mounted) {
        setState(() {
          _vitLabel = targetLabel;
          _vitApproved = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              targetLabel == 'not_waste'
                  ? 'Hotovo – model ViT se naučil, že tohle není odpad.'
                  : 'Fotka byla uložena pro okamžité doučení ViT.',
            ),
          ),
        );
        Navigator.pop(context, true);
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nepodařilo se doučit model ViT.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyVit = false);
    }
  }

  Future<void> _removeVit() async {
    setState(() => _busyVit = true);
    try {
      await widget.api.removeVitExample(widget.item.id);
      if (mounted) {
        setState(() => _vitApproved = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Fotka byla odebrána z doučení ViT.')),
        );
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nepodařilo se odebrat fotku z doučení ViT.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyVit = false);
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await widget.api.updateHistory(
        widget.item.id,
        userCategory: _userCategory,
        userNote: _noteCtrl.text,
        includeUserCategory: true,
        includeUserNote: true,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nepodařilo se uložit změny.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    try {
      await widget.api.deleteHistory(widget.item.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nepodařilo se záznam smazat.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = widget.item;
    final cat = item.category;
    final fg = onColor(cat.color);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (_, ctrl) => ListView(
        controller: ctrl,
        padding: EdgeInsets.fromLTRB(
            20, 12, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: scheme.outline,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ColoredBox(
                color: Colors.black12,
                child: Image.network(
                  widget.api.resolveUrl(item.imageUrl),
                  headers: widget.api.authHeaders,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: cat.color,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  cat.name,
                  style: theme.textTheme.labelLarge?.copyWith(color: fg),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${(item.confidence * 100).round()} % · ${_formatDate(item.createdAt)}',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: Text(item.name, style: theme.textTheme.headlineSmall)),
              const SizedBox(width: 8),
              _ModelBadge(model: item.model),
            ],
          ),
          const SizedBox(height: 4),
          Text('Kam vyhodit: ${cat.bin}', style: theme.textTheme.titleMedium),
          if (cat.tip.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(cat.tip, style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: 16),
          Text('Jak AI rozhodla (${_formatModelDetail(item.model)})', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final d in item.detections.take(5)) ...[
            Row(
              children: [
                SizedBox(width: 110, child: Text(d.name, overflow: TextOverflow.ellipsis)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: d.confidence.clamp(0.0, 1.0),
                      minHeight: 7,
                    ),
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${(d.confidence * 100).round()} %',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (item.nearestPlace != null) ...[
            const SizedBox(height: 12),
            Text('Navržené nejbližší místo', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Material(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              child: PlaceRow(place: item.nearestPlace!, color: cat.color),
            ),
          ],
          if (widget.api.isLoggedIn && widget.labels.isNotEmpty) ...[
            const SizedBox(height: 18),
            Material(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _vitApproved
                          ? '🎓 Doučeno v modelu ViT'
                          : '🎓 Okamžité doučení modelu ViT',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Uloží SigLIP 2 embedding této fotky, aby příští podobný obal ViT rozpoznal hned.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _vitLabel,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Správný druh odpadu pro ViT',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: [
                        for (final l in widget.labels)
                          DropdownMenuItem<String>(
                            value: l.key,
                            child: Text(
                              '${l.name} → ${l.categoryName}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _busyVit
                          ? null
                          : (v) {
                              if (v != null) setState(() => _vitLabel = v);
                            },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _busyVit ? null : _approveVit,
                            icon: _busyVit
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.school_outlined),
                            label: Text(
                              _vitApproved ? 'Aktualizovat štítek ViT' : 'Doučit ViT touto fotkou',
                            ),
                          ),
                        ),
                        if (_vitApproved) ...[
                          const SizedBox(width: 8),
                          IconButton.outlined(
                            tooltip: 'Odebrat z doučení ViT',
                            onPressed: _busyVit ? null : _removeVit,
                            icon: Icon(Icons.remove_circle_outline, color: scheme.error),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                        side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
                      ),
                      onPressed: _busyVit ? null : () => _approveVit('not_waste'),
                      icon: const Icon(Icons.block),
                      label: Text(
                        (_vitApproved && _vitLabel == 'not_waste')
                            ? 'Označeno jako „Není odpad“ ✓'
                            : 'Není odpad',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text('Poznámka / návrh uživatele', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (widget.categories.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              initialValue: _userCategory,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Navržená kategorie (pokud AI rozhodla jinak)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Souhlasím s rozhodnutím AI'),
                ),
                for (final c in widget.categories)
                  DropdownMenuItem<String?>(
                    value: c.key,
                    child: Text('${c.name} – ${c.bin}', overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _busy ? null : (v) => setState(() => _userCategory = v),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: 'Poznámka / informace',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              counterText: '',
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : _save,
                  child: const Text('Uložit změny'),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.outlined(
                tooltip: 'Smazat záznam',
                onPressed: _busy ? null : _delete,
                icon: Icon(Icons.delete_outline, color: scheme.error),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

bool _isVitModel(String model) {
  final m = model.toLowerCase();
  return m.contains('vit') || m.contains('siglip');
}

String _formatModelBadge(String model) => _isVitModel(model) ? 'Model: ViT' : 'Model: YOLO';

String _formatModelDetail(String model) {
  final trimmed = model.trim();
  if (_isVitModel(trimmed)) {
    return trimmed.isEmpty ? 'Model: ViT' : 'Model: $trimmed';
  }
  return trimmed.isEmpty ? 'Model: YOLO' : 'Model: YOLO · $trimmed';
}

class _ModelBadge extends StatelessWidget {
  final String model;

  const _ModelBadge({required this.model});

  @override
  Widget build(BuildContext context) {
    final isVit = _isVitModel(model);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isVit
        ? (isDark ? const Color(0xFF6CCB98) : const Color(0xFF17633F))
        : (isDark ? const Color(0xFFF5C565) : const Color(0xFF9A6500));
    final bg = fg.withValues(alpha: isDark ? 0.18 : 0.14);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        _formatModelBadge(model),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

String _formatDate(DateTime dt) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${dt.day}.${dt.month}. ${two(dt.hour)}:${two(dt.minute)}';
}
