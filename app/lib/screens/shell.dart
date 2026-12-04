import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'map_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import 'swap_screen.dart';

/// Kostra appky: spodní menu se čtyřmi sekcemi. Každá sekce si drží svůj stav,
/// i když se mezi nimi přepíná.
class Shell extends StatefulWidget {
  final ApiService api;

  const Shell({super.key, required this.api});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  bool _ready = false;
  final _visited = <int>{0}; // mapa se načte (a zeptá na polohu) až při prvním otevření

  @override
  void initState() {
    super.initState();
    widget.api.loadSavedUrl().whenComplete(() {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold();
    final api = widget.api;
    final pages = <Widget>[
      ScanScreen(api: api),
      _visited.contains(1) ? MapScreen(api: api) : const SizedBox.shrink(),
      const SwapScreen(),
      SettingsScreen(api: api),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          _visited.add(i);
        }),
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
