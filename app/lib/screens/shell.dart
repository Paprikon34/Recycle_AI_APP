import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'history_screen.dart';
import 'map_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import 'swap_screen.dart';

/// Kostra appky: spodní menu s pěti sekcemi.
/// Nepřihlášený uživatel vidí v Přehledu jen své fotky, přihlášený vidí vše.
class Shell extends StatefulWidget {
  final ApiService api;

  const Shell({super.key, required this.api});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  bool _ready = false;
  final _visited = <int>{0}; // mapa a přehled se načtou až při prvním otevření
  final _historyKey = GlobalKey<HistoryScreenState>();
  bool _historyDirty = false;

  @override
  void initState() {
    super.initState();
    widget.api.loadSavedUrl().whenComplete(() {
      if (mounted) setState(() => _ready = true);
    });
  }

  void _markHistoryDirty() {
    _historyDirty = true;
    if (_tab == 2) {
      _historyKey.currentState?.reload();
      _historyDirty = false;
    }
  }

  void _onAuthChanged() {
    if (!mounted) return;
    setState(() {});
    _markHistoryDirty();
  }

  void _selectTab(int i) {
    final wasVisited = _visited.contains(i);
    setState(() {
      _tab = i;
      _visited.add(i);
    });
    if (i == 2 && wasVisited && _historyDirty) {
      _historyKey.currentState?.reload();
      _historyDirty = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold();
    final api = widget.api;
    final pages = <Widget>[
      ScanScreen(api: api, onHistoryChanged: _markHistoryDirty),
      _visited.contains(1) ? MapScreen(api: api) : const SizedBox.shrink(),
      _visited.contains(2)
          ? HistoryScreen(key: _historyKey, api: api)
          : const SizedBox.shrink(),
      const SwapScreen(),
      SettingsScreen(api: api, onAuthChanged: _onAuthChanged),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.photo_camera_outlined),
            selectedIcon: Icon(Icons.photo_camera),
            label: 'Třídit',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Mapa',
          ),
          NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            selectedIcon: Icon(Icons.photo_library),
            label: 'Přehled',
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_horiz),
            label: 'SWAP',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Nastavení',
          ),
        ],
      ),
    );
  }
}
