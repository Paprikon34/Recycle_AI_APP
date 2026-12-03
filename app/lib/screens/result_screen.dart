import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/recognition_result.dart';

/// Výsledek: co to je, do jakého kontejneru, tip a další možnosti.
class ResultScreen extends StatelessWidget {
  final XFile photo;
  final RecognitionResult result;

  const ResultScreen({super.key, required this.photo, required this.result});

  Color _parseHex(String hex) =>
      Color(int.parse(hex.replaceFirst('#', ''), radix: 16) | 0xFF000000);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final binColor = _parseHex(result.binColor);
    final percent = (result.confidence * 100).round();

    return Scaffold(
      appBar: AppBar(title: const Text('Výsledek')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: FutureBuilder(
                future: photo.readAsBytes(),
                builder: (_, snap) => snap.hasData
                    ? Image.memory(snap.data!, fit: BoxFit.cover)
                    : const ColoredBox(color: Colors.black26),
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (result.isUncommon)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Chip(
                avatar: const Icon(Icons.lightbulb, size: 18),
                label: const Text('Tohle lidi často třídí špatně'),
                backgroundColor: theme.colorScheme.tertiaryContainer,
              ),
            ),
          Text(result.name,
              style: theme.textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          Text('Jistota AI: $percent %', style: theme.textTheme.bodySmall),
          const SizedBox(height: 16),
          Card(
            color: binColor.withValues(alpha: 0.18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: binColor, width: 2),
            ),
            child: ListTile(
              leading: Icon(Icons.delete_outline, color: binColor, size: 36),
              title: const Text('Kam s tím?'),
              subtitle: Text(result.bin, style: theme.textTheme.titleMedium),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Věděl jsi, že…'),
              subtitle: Text(result.tip),
            ),
          ),
          if (result.alternatives.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Není to ono? Mohlo by to být:',
                style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: result.alternatives
                  .map((a) => Chip(
                      label: Text('${a.name} (${(a.confidence * 100).round()} %)')))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}
