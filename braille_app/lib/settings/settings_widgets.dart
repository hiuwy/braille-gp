import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/app_theme.dart';

List<Widget> dividedTiles(BuildContext context, List<Widget> tiles) {
  final faint = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12);

  return [
    for (int i = 0; i < tiles.length; i++) ...[
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: tiles[i],
      ),
      if (i < tiles.length - 1)
        Divider(
          height: 1,
          thickness: 1,
          indent: 16,
          endIndent: 16,
          color: faint,
        ),
    ],
  ];
}

class SettingsMenuCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String summary;
  final VoidCallback onTap;
  final String? hint;

  const SettingsMenuCard({
    this.hint,
    super.key,
    required this.icon,
    required this.title,
    required this.summary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        container: true,
        button: true,
        label: '$title settings. $summary',
        hint: hint ?? 'Opens $title settings',
        onTap: onTap,
        excludeSemantics: true,
        child: Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: Icon(icon, size: 32, color: scheme.primary),
            title: Text(
              title,
              style: const TextStyle(
                fontFamily: monoFont,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: Text(summary),
            trailing: const Icon(Icons.chevron_right),
            onTap: onTap,
          ),
        ),
      ),
    );
  }
}
