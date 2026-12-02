import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/app_theme.dart';
import 'package:braille_app/core/bluetooth.dart';
import 'package:braille_app/library/alphabet_game.dart';
import 'package:braille_app/library/braille_alphabet_page.dart';

class LibraryTab extends StatelessWidget {
  final BrailleDevice device;

  const LibraryTab({super.key, required this.device});

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _LibraryCard(
            icon: Icons.grid_view,
            title: 'Braille',
            description: 'All 26 letters, tap to hear',
            onTap: () => _open(context, const BrailleAlphabetPage()),
          ),
          _LibraryCard(
            icon: Icons.abc,
            title: 'Alphabet',
            description: 'Practise letters in a round',
            onTap: () => _open(context, AlphabetGamePage(device: device)),
          ),
        ],
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _LibraryCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          leading: Icon(icon, size: 36, color: scheme.primary),
          title: Text(
            title,
            style: const TextStyle(
              fontFamily: monoFont,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(description),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
    );
  }
}