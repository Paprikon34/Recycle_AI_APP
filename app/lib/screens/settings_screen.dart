import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';

/// Sekce Nastavení: adresa AI serveru, přihlášení a správa ukládání / přehledu (jen pro přihlášené).
class SettingsScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback? onAuthChanged;

  const SettingsScreen({super.key, required this.api, this.onAuthChanged});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool? _online; // null = ověřuji
  bool _busySetting = false;
  bool _downloadingApk = false;

  Future<void> _downloadApk() async {
    if (_downloadingApk) return;
    setState(() => _downloadingApk = true);
    try {
      final url = await widget.api.getApkDownloadUrl();
      if (!mounted) return;
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Stahování se nepodařilo spustit.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aplikaci se nepodařilo stáhnout.')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingApk = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _online = null);
    final ok = await widget.api.isOnline();
    if (ok) await widget.api.refreshAuth();
    if (mounted) {
      setState(() => _online = ok);
      widget.onAuthChanged?.call();
    }
  }

  Future<void> _editServer() async {
    final url = await showDialog<String>(
      context: context,
      builder: (_) => _ServerDialog(initial: widget.api.baseUrl),
    );
    if (url == null || url.trim().isEmpty) return;
    await widget.api.saveUrl(url);
    if (mounted) {
      setState(() {});
      widget.onAuthChanged?.call();
    }
    await _check();
  }

  Future<void> _login() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _LoginDialog(api: widget.api),
    );
    if (ok == true && mounted) {
      setState(() {});
      widget.onAuthChanged?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Přihlášen jako ${widget.api.username}.')),
      );
    }
  }

  Future<void> _logout() async {
    await widget.api.logout();
    if (mounted) {
      setState(() {});
      widget.onAuthChanged?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Byl jsi odhlášen.')),
      );
    }
  }

  Future<void> _selectModel(String backend) async {
    if (_busySetting || widget.api.selectedModel == backend) return;
    setState(() => _busySetting = true);
    try {
      await widget.api.setSelectedModel(backend);
      if (mounted) {
        setState(() {});
        widget.onAuthChanged?.call();
        final label = backend == 'vit' ? 'ViT (SigLIP 2)' : 'YOLO (waste.pt)';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Model pro rozpoznávání nastaven na $label.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nepodařilo se uložit výběr modelu na server.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busySetting = false);
    }
  }

  Future<void> _toggleSavePhotos(bool enabled) async {
    setState(() => _busySetting = true);
    try {
      await widget.api.setServerSavePhotos(enabled);
      if (mounted) setState(() {});
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nepodařilo se uložit nastavení na server.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busySetting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final loggedIn = widget.api.isLoggedIn;
    final (statusText, statusColor) = switch (_online) {
      null => ('Ověřuji…', scheme.onSurfaceVariant),
      true => ('Připojeno', const Color(0xFF2E9D5B)),
      false => ('Nedostupný', scheme.error),
    };

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('Nastavení', style: theme.textTheme.displaySmall),
          ),
          const SizedBox(height: 24),
          _Group(title: 'AI server', children: [
            ListTile(
              title: const Text('Adresa serveru'),
              subtitle: Text(widget.api.baseUrl),
              trailing: const Icon(Icons.chevron_right),
              onTap: _editServer,
            ),
            ListTile(
              title: const Text('Stav'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 10, color: statusColor),
                  const SizedBox(width: 8),
                  Text(statusText, style: theme.textTheme.bodyLarge),
                ],
              ),
              onTap: _check,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Model pro rozpoznávání', style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 4),
                  Text(
                    widget.api.selectedModel == 'vit'
                        ? 'ViT (SigLIP 2) · 14 kategorií, vyšší přesnost (~1 s)'
                        : 'YOLO (waste.pt) · 6 základních kategorií, nejrychlejší (~0,1 s)',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment<String>(
                          value: 'vit',
                          label: Text('ViT'),
                          icon: Icon(Icons.auto_awesome, size: 18),
                        ),
                        ButtonSegment<String>(
                          value: 'yolo',
                          label: Text('YOLO'),
                          icon: Icon(Icons.bolt, size: 18),
                        ),
                      ],
                      selected: {widget.api.selectedModel},
                      onSelectionChanged: _busySetting
                          ? null
                          : (sel) {
                              if (sel.isNotEmpty) _selectModel(sel.first);
                            },
                    ),
                  ),
                  if (loggedIn) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Jako přihlášený admin tím měníš i výchozí model serveru.',
                      style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ]),
          const SizedBox(height: 24),
          _Group(
            title: 'Přihlášení a správa',
            children: [
              if (!loggedIn)
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Přihlásit se'),
                  subtitle: const Text('Přístup k ukládání fotek a webovému přehledu'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _login,
                )
              else ...[
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text('Přihlášen jako ${widget.api.username}'),
                  trailing: TextButton(
                    onPressed: _logout,
                    child: const Text('Odhlásit'),
                  ),
                ),
                SwitchListTile.adaptive(
                  title: const Text('Ukládat nafocené fotky'),
                  subtitle: const Text('Ukládá fotky uživatelů a rozhodnutí AI do přehledu'),
                  value: widget.api.serverSavePhotos,
                  onChanged: _busySetting ? null : _toggleSavePhotos,
                ),
                ListTile(
                  title: const Text('Webový přehled nafocených obalů'),
                  subtitle: Text(widget.api.resolveUrl('/prehled')),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(
                    Uri.parse(widget.api.resolveUrl('/prehled')),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.download),
                  title: const Text('Stáhnout aplikaci'),
                  subtitle: const Text('Instalační soubor pro Android (Recycle_AI.apk)'),
                  trailing: _downloadingApk
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.android),
                  onTap: _downloadingApk ? null : _downloadApk,
                ),
              ],
            ],
          ),
          const SizedBox(height: 24),
          const _Group(title: 'O aplikaci', children: [
            ListTile(
              title: Text('Mapová data'),
              subtitle: Text('© přispěvatelé OpenStreetMap, licence ODbL'),
            ),
            ListTile(
              title: Text('Verze'),
              trailing: Text('0.1.0'),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Seskupené řádky v zaobleném bloku (jako nastavení v iPhonu).
class _Group extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Group({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(title,
              style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurfaceVariant)),
        ),
        Material(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(indent: 16),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LoginDialog extends StatefulWidget {
  final ApiService api;

  const _LoginDialog({required this.api});

  @override
  State<_LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<_LoginDialog> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_userCtrl.text.trim().isEmpty || _passCtrl.text.isEmpty) {
      setState(() => _error = 'Vyplň uživatelské jméno i heslo.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.login(_userCtrl.text, _passCtrl.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Server neodpovídá.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Přihlášení'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _userCtrl,
            autofocus: true,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Uživatelské jméno'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _passCtrl,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _loading ? null : _submit(),
            decoration: const InputDecoration(labelText: 'Heslo'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context, false),
          child: const Text('Zrušit'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Přihlásit'),
        ),
      ],
    );
  }
}

class _ServerDialog extends StatefulWidget {
  final String initial;

  const _ServerDialog({required this.initial});

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Adresa serveru'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: TextInputAction.done,
        onSubmitted: (v) => Navigator.pop(context, v),
        decoration: const InputDecoration(hintText: 'http://192.168.1.50:8000'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Zrušit')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: const Text('Uložit'),
        ),
      ],
    );
  }
}
