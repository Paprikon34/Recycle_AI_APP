import 'package:flutter/material.dart';

import '../services/api_service.dart';

/// Sekce Nastavení: adresa AI serveru, jeho stav a informace o appce.
class SettingsScreen extends StatefulWidget {
  final ApiService api;

  const SettingsScreen({super.key, required this.api});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool? _online; // null = ověřuji

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _online = null);
    final ok = await widget.api.isOnline();
    if (mounted) setState(() => _online = ok);
  }

  Future<void> _editServer() async {
    final url = await showDialog<String>(
      context: context,
      builder: (_) => _ServerDialog(initial: widget.api.baseUrl),
    );
    if (url == null || url.trim().isEmpty) return;
    await widget.api.saveUrl(url);
    if (mounted) setState(() {});
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
          ]),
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
