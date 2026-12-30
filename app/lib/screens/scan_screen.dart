import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_service.dart';
import 'result_screen.dart';

/// Sekce Třídit: hledáček (klepnutím se otevře fotoaparát) a výběr z galerie.
class ScanScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback? onHistoryChanged;

  const ScanScreen({super.key, required this.api, this.onHistoryChanged});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _picker = ImagePicker();
  bool _loading = false;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _checkServer();
  }

  Future<void> _checkServer() async {
    final ok = await widget.api.isOnline();
    if (mounted) setState(() => _offline = !ok);
  }

  Future<void> _pick(ImageSource source) async {
    final XFile? photo;
    try {
      photo = await _picker.pickImage(
        source: source,
        maxWidth: 1280, // menší fotka = rychlejší odeslání; YOLO stejně pracuje s 640 px
        imageQuality: 85,
      );
    } catch (_) {
      _snack('Fotoaparát ani galerii nejde otevřít. Povol appce přístup v Nastavení telefonu.');
      return;
    }
    if (photo == null || !mounted) return;
    await _recognizePhoto(photo);
  }

  Future<void> _recognizePhoto(XFile selected, {bool force = false}) async {
    setState(() => _loading = true);
    var retryForce = false;
    try {
      final result = await widget.api.recognize(selected, force: force);
      if (!mounted) return;
      setState(() => _offline = false);
      if (result.scanId != null) {
        widget.onHistoryChanged?.call();
      }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ResultScreen(
          photo: selected,
          result: result,
          api: widget.api,
          onSaved: widget.onHistoryChanged,
        ),
      ));
    } on ApiException catch (e) {
      if (e.canForce && !force && mounted) {
        retryForce = await _askForceRecognize(e.message);
      } else {
        _snack(e.message);
      }
    } catch (_) {
      setState(() => _offline = true);
      _snack('Server neodpovídá. Zkontroluj připojení nebo adresu serveru v Nastavení.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (retryForce && mounted) {
      await _recognizePhoto(selected, force: true);
    }
  }

  Future<bool> _askForceRecognize(String message) async {
    final choice = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tohle nevypadá jako odpad'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Pleteš se, je to odpad'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vyfotit znovu'),
          ),
        ],
      ),
    );
    return choice == true;
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Při velkém písmu se obsah nevejde -> celá obrazovka se dá posouvat;
    // jinak hledáček vyplní zbylé místo.
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: SliverList.list(children: [
              Text('Kam s tím?', style: theme.textTheme.displaySmall),
              const SizedBox(height: 6),
              Text(
                'Vyfoť věc, kterou chceš vyhodit. Řekneme ti, do jakého kontejneru patří '
                'a kde je nejbližší.',
                style: theme.textTheme.bodyLarge
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    widget.api.selectedModel == 'yolo'
                        ? 'Aktivní model: YOLO (změníš v Nastavení)'
                        : 'Aktivní model: ViT (změníš v Nastavení)',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
              if (_offline) ...[
                const SizedBox(height: 12),
                _OfflineNotice(onRetry: _checkServer),
              ],
              const SizedBox(height: 20),
            ]),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 220),
                      child: _Viewfinder(
                        loading: _loading,
                        onTap: _loading ? null : () => _pick(ImageSource.camera),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _loading ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Vybrat fotku z galerie'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Velká plocha s rohy hledáčku. Je to hlavní tlačítko obrazovky.
class _Viewfinder extends StatelessWidget {
  final bool loading;
  final VoidCallback? onTap;

  const _Viewfinder({required this.loading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      label: loading ? 'Rozpoznávám fotku' : 'Vyfotit odpad',
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: CustomPaint(
            painter: _CornerBrackets(color: scheme.primary),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: loading
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text('Rozpoznávám…', style: theme.textTheme.titleMedium),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.photo_camera, size: 34, color: scheme.onPrimary),
                          ),
                          const SizedBox(height: 16),
                          Text('Vyfotit', style: theme.textTheme.headlineSmall),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CornerBrackets extends CustomPainter {
  final Color color;

  _CornerBrackets({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 22.0, len = 34.0, r = 10.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final l = inset, t = inset, rgt = size.width - inset, b = size.height - inset;
    for (final path in [
      Path()..moveTo(l, t + len)..lineTo(l, t + r)..arcToPoint(Offset(l + r, t), radius: const Radius.circular(r))..lineTo(l + len, t),
      Path()..moveTo(rgt - len, t)..lineTo(rgt - r, t)..arcToPoint(Offset(rgt, t + r), radius: const Radius.circular(r))..lineTo(rgt, t + len),
      Path()..moveTo(rgt, b - len)..lineTo(rgt, b - r)..arcToPoint(Offset(rgt - r, b), radius: const Radius.circular(r))..lineTo(rgt - len, b),
      Path()..moveTo(l + len, b)..lineTo(l + r, b)..arcToPoint(Offset(l, b - r), radius: const Radius.circular(r))..lineTo(l, b - len),
    ]) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_CornerBrackets old) => old.color != color;
}

class _OfflineNotice extends StatelessWidget {
  final VoidCallback onRetry;

  const _OfflineNotice({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off, color: scheme.error, size: 20),
          const SizedBox(width: 10),
          const Expanded(child: Text('Server je nedostupný. Adresu změníš v Nastavení.')),
          TextButton(onPressed: onRetry, child: const Text('Zkusit znovu')),
        ],
      ),
    );
  }
}
