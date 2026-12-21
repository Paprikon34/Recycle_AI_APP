import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'history_screen.dart';
import 'map_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import 'swap_screen.dart';

enum _Section { scan, map, history, swap, settings }

/// Kostra appky: veřejně 4 sekce, po přihlášení přibude sekce Přehled.
class Shell extends StatefulWidget {
  final ApiService api;

  const Shell({super.key, required this.api});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  _Section _active = _Section.scan;
  bool _ready = false;
  final _visited = <_Section>{_Section.scan};
  final _historyKey = GlobalKey<HistoryScreenState>();
  bool _historyDirty = false;

  @override
  void initState() {
    super.initState();
    widget.api.loadSavedUrl().whenComplete(() {
      if (mounted) setState(() => _ready = true);
    });
  }

  List<_Section> get _sections => [
        _Section.scan,
        _Section.map,
        if (widget.api.isLoggedIn) _Section.history,
        _Section.swap,
        _Section.settings,
      ];

  void _markHistoryDirty() {
    _historyDirty = true;
    if (_active == _Section.history) {
      _historyKey.currentState?.reload();
      _historyDirty = false;
    }
  }

  void _onAuthChanged() {
    if (!mounted) return;
    setState(() {
      if (!widget.api.isLoggedIn && _active == _Section.history) {
        _active = _Section.settings;
      }
      if (!widget.api.isLoggedIn) {
        _visited.remove(_Section.history);
      }
    });
  }

  void _selectIndex(int i) {
    final target = _sections[i];
    final wasVisited = _visited.contains(target);
    setState(() {
      _active = target;
      _visited.add(target);
    });
    if (target == _Section.history && wasVisited && _historyDirty) {
      _historyKey.currentState?.reload();
      _historyDirty = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold();
    final api = widget.api;
    final sections = _sections;
    final selectedIndex = sections.indexOf(_active).clamp(0, sections.length - 1);

    final pages = <Widget>[
      for (final s in sections)
        switch (s) {
          _Section.scan => ScanScreen(api: api, onHistoryChanged: _markHistoryDirty),
          _Section.map =>
            _visited.contains(_Section.map) ? MapScreen(api: api) : const SizedBox.shrink(),
          _Section.history => _visited.contains(_Section.history)
              ? HistoryScreen(key: _historyKey, api: api)
              : const SizedBox.shrink(),
          _Section.swap => const SwapScreen(),
          _Section.settings => SettingsScreen(api: api, onAuthChanged: _onAuthChanged),
        },
    ];

    final destinations = <NavigationDestination>[
      for (final s in sections)
        switch (s) {
          _Section.scan => const NavigationDestination(
              icon: Icon(Icons.photo_camera_outlined),
              selectedIcon: Icon(Icons.photo_camera),
              label: 'Třídit',
            ),
          _Section.map => const NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              label: 'Mapa',
            ),
          _Section.history => const NavigationDestination(
              icon: Icon(Icons.photo_library_outlined),
              selectedIcon: Icon(Icons.photo_library),
              label: 'Přehled',
            ),
          _Section.swap => const NavigationDestination(
              icon: Icon(Icons.swap_horiz),
              label: 'SWAP',
            ),
          _Section.settings => const NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Nastavení',
            ),
        },
    ];

    return Scaffold(
      body: IndexedStack(index: selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: _selectIndex,
        destinations: destinations,
      ),
    );
  }
}
