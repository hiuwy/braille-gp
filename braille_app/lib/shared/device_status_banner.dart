import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/bluetooth.dart';

/// Shows what the physical braille device needs from the user, such as
/// "Lower all six dots" after an answer. Takes no space when there is
/// nothing to say (including when no device is connected).
class DeviceStatusBanner extends StatelessWidget {
  final BrailleDevice device;

  const DeviceStatusBanner({super.key, required this.device});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: device,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;

        final String? message;
        final IconData icon;
        if (device.needsDotsLowered) {
          message = 'Lower all six dots on the device to continue';
          icon = Icons.keyboard_double_arrow_down;
        } else if (device.isConnected && device.answerPending) {
          message = 'Waiting for the device';
          icon = Icons.hourglass_top;
        } else {
          message = null;
          icon = Icons.check;
        }

        if (message == null) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Semantics(
            container: true,
            liveRegion: true,
            label: 'Braille device: $message',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: scheme.onTertiaryContainer),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      message,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
