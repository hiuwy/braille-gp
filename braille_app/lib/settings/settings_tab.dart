import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/app_settings.dart';
import 'package:braille_app/core/bluetooth.dart';
import 'package:braille_app/settings/settings_widgets.dart';
import 'package:braille_app/settings/speech_settings_page.dart';
import 'package:braille_app/settings/visual_settings_page.dart';
import 'package:braille_app/tutorial/onboarding_tutorial.dart';

class SettingsTab extends StatelessWidget {
  final AppSettings settings;
  final BrailleDevice device;

  const SettingsTab({super.key, required this.settings, required this.device});

  String _visualSummary() {
    final mode = settings.themeMode == ThemeMode.dark ? 'dark' : 'light';
    final size = (settings.textScale * 100).round();
    final bold = settings.boldText ? ', bold' : '';
    return '$mode mode, text size $size%$bold';
  }

  String _speechSummary() {
    if (!settings.speechEnabled) return 'speech off';

    final speed = settings.speechRate.toStringAsFixed(2);
    final volume = (settings.speechVolume * 100).round();
    return 'speech on, speed ${speed}x, volume $volume%';
  }

  String _deviceSemantics() {
    return 'braille device. ${device.statusText}';
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, device]),
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Semantics(
                container: true,
                button: true,
                label: _deviceSemantics(),
                hint: device.isConnected
                    ? null
                    : 'tap to search for the braille device again',
                onTap: device.scanForBrailleDevice,
                excludeSemantics: true,
                child: Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Icon(
                      device.isConnected
                          ? Icons.bluetooth_connected
                          : Icons.bluetooth_disabled,
                      size: 32,
                    ),
                    title: const Text(
                      'Braille Device',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(device.statusText),
                    trailing: ElevatedButton(
                      onPressed: device.scanForBrailleDevice,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: device.isConnected
                            ? Colors.green
                            : Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        device.isConnected ? 'connected' : 'not found',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  secondary: const Icon(Icons.accessibility_new, size: 32),
                  title: const Text(
                    'Screen Reader Preview',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'shows the labels a screen reader reads and says them aloud'
                  ),
                  value: settings.screenReaderMode,
                  // The tile already reads as "switch, on/off".
                  onChanged: (value) => settings.screenReaderMode = value,
                ),
              ),

              SettingsMenuCard(
                icon: Icons.visibility,
                title: 'Visual',
                summary: _visualSummary(),
                hint: 'Opens theme, text size, density and colour options',
                onTap: () =>
                    _open(context, VisualSettingsPage(settings: settings)),
              ),

              SettingsMenuCard(
                icon: Icons.record_voice_over,
                title: 'Text-to-Speech',
                summary: _speechSummary(),
                hint: 'Opens speech on or off, speed and volume',
                onTap: () =>
                    _open(context, SpeechSettingsPage(settings: settings)),
              ),

              SettingsMenuCard(
                icon: Icons.help_outline,
                title: 'Tutorial',
                summary: 'how to use the app and the braille device',
                hint: 'Opens the tutorial again',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (routeContext) => OnboardingScreen(
                      isReplay: true,
                      onDone: () => Navigator.of(routeContext).pop(),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
