import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/app_theme.dart';
import 'package:braille_app/core/settings_scope.dart';
import 'package:braille_app/core/tts.dart';

class DotGrid extends StatelessWidget {
  final Set<int> pressed;
  final Set<int> highlighted;
  final ValueChanged<int> onTap;

  const DotGrid({
    super.key,
    required this.pressed,
    this.highlighted = const {},
    required this.onTap,
  });

  Widget _buildDot(BuildContext context, int bit) {
    final scheme = Theme.of(context).colorScheme;
    final number = bit.bitLength;
    final isPressed = pressed.contains(bit);
    final isHint = highlighted.contains(bit);

    final Color fill;
    if (isPressed) {
      fill = scheme.primary;
    } else if (isHint) {
      fill = scheme.primary.withValues(alpha: 0.28);
    } else {
      fill = scheme.surfaceContainerHighest;
    }

    final ringColor = (isHint && !isPressed)
        ? scheme.primary
        : Colors.transparent;

    final numberColor = isPressed ? scheme.onPrimary : scheme.onSurfaceVariant;

    // With the screen reader on, say the dot's new position right away,
    // instead of reading the whole button description.
    void handleTap() {
      final settings = SettingsScope.of(context);
      if (settings.screenReaderMode) {
        textToSpeech('Dot $number ${isPressed ? 'down' : 'up'}', force: true);
      }
      onTap(bit);
    }

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Semantics(
        label: 'Dot $number',
        value: isPressed ? 'up' : 'down',
        hint: isHint ? 'Part of the letter' : null,
        button: true,
        onTap: handleTap,
        excludeSemantics: true,
        child: Material(
          color: fill,
          shape: CircleBorder(side: BorderSide(color: ringColor, width: 3)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: handleTap,
            child: SizedBox(
              width: 68,
              height: 68,
              child: Center(
                child: Text(
                  '$number',
                  style: TextStyle(
                    fontFamily: monoFont,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: numberColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Braille cell, dots 1 to 3 on the left, 4 to 6 on the right',
      child: _buildGrid(context),
    );
  }

  Widget _buildGrid(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Column(
          children: [
            _buildDot(context, 1),
            _buildDot(context, 2),
            _buildDot(context, 4),
          ],
        ),
        Column(
          children: [
            _buildDot(context, 8),
            _buildDot(context, 16),
            _buildDot(context, 32),
          ],
        ),
      ],
    );
  }
}
