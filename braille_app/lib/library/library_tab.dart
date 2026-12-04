import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/app_theme.dart';
import 'package:braille_app/core/bluetooth.dart';
import 'package:braille_app/library/alphabet_game.dart';
import 'package:braille_app/library/braille_alphabet_page.dart';
import 'package:braille_app/library/scores_page.dart';

class LibraryTab extends StatelessWidget {
  final BrailleDevice device;

  const LibraryTab({super.key, required this.device});

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Library')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _LibraryButton(
            icon: Icons.collections_bookmark_outlined,
            title: 'Braille Board',
            description: 'all 26 letters, tap to hear the dots of a letter',
            hint: 'Opens the braille alphabet. Tap a letter to hear its dots',
            onPressed: () => _open(context, const BrailleAlphabetPage()),
          ),
          _LibraryButton(
            icon: Icons.videogame_asset_outlined,
            title: 'Alphabet Practice',
            description: 'practise single letters and see your results',
            hint: 'Opens the alphabet game. Type each letter shown',
            onPressed: () => _open(context, AlphabetGamePage(device: device)),
          ),
          _LibraryButton(
            icon: Icons.emoji_events_outlined,
            title: 'Scores & Progress',
            description: 'view past scores and personal bests',
            hint: 'Opens your score history, high scores and learning progress',
            onPressed: () => _open(context, const ScoresPage()),
          ),
        ],
      ),
    );
  }
}

/// A large, full-width button that opens one section of the library.
class _LibraryButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String hint;
  final VoidCallback onPressed;

  const _LibraryButton({
    required this.icon,
    required this.title,
    required this.description,
    required this.hint,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        container: true,
        button: true,
        label: '$title. $description',
        hint: hint,
        onTap: onPressed,
        excludeSemantics: true,
        child: FilledButton.tonal(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(96),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            alignment: AlignmentDirectional.centerStart,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 40, color: scheme.primary),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: monoFont,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.normal,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
