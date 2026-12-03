import 'package:flutter/material.dart';

import 'screens/home_screen.dart';

void main() {
  runApp(const RecycleAiApp());
}

class RecycleAiApp extends StatelessWidget {
  const RecycleAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Recycle AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E7D32),
          brightness: Brightness.dark,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
