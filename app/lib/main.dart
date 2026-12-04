import 'package:flutter/material.dart';

import 'screens/shell.dart';
import 'services/api_service.dart';
import 'theme.dart';

void main() {
  runApp(const RecycleAiApp());
}

class RecycleAiApp extends StatelessWidget {
  final ApiService? api;

  const RecycleAiApp({super.key, this.api});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Recycle AI',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: Shell(api: api ?? ApiService()),
    );
  }
}
