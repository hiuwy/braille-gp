import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/settings_scope.dart';

class ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  /// What happens when the button is pressed, read by screen readers after
  /// the label (for example "Checks the dots you entered").
  final String? hint;

  const ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: label,
      hint: hint,
      onTap: onPressed,
      excludeSemantics: true,
      child: _buildButton(context),
    );
  }

  Widget _buildButton(BuildContext context) {
    final useIcons = SettingsScope.of(context).iconButtons;

    if (useIcons) {
      final style = IconButton.styleFrom(
        minimumSize: const Size(56, 56),
        iconSize: 28,
      );

      if (primary) {
        return IconButton.filled(
          onPressed: onPressed,
          icon: Icon(icon),
          tooltip: label,
          style: style,
        );
      }

      return IconButton.filledTonal(
        onPressed: onPressed,
        icon: Icon(icon),
        tooltip: label,
        style: style,
      );
    }

    if (primary) {
      return FilledButton(onPressed: onPressed, child: Text(label));
    }

    return FilledButton.tonal(onPressed: onPressed, child: Text(label));
  }
}
