import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/tts.dart';
import 'package:braille_app/core/app_settings.dart';
import 'package:braille_app/settings/settings_widgets.dart';

class SpeechSettingsPage extends StatelessWidget {
  final AppSettings settings;

  const SpeechSettingsPage({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Text-to-Speech')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: dividedTiles(context, [
              SwitchListTile(
                title: const Text('speech feedback'),
                subtitle: const Text('spoken letters, answers and results'),
                secondary: Icon(
                  settings.speechEnabled ? Icons.volume_up : Icons.volume_off,
                ),
                value: settings.speechEnabled,
                onChanged: (value) => settings.speechEnabled = value,
              ),

              ListTile(
                leading: const Icon(Icons.speed),
                title: const Text('speech speed'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'speech speed',
                    child: Slider(
                      value: settings.speechRate,
                      min: 0.5,
                      max: 2.0,
                      divisions: 6,
                      label: '${settings.speechRate.toStringAsFixed(2)}x',
                      semanticFormatterCallback: (value) =>
                          '${value.toStringAsFixed(2)} times normal speed',
                      onChanged: settings.speechEnabled
                          ? (value) => settings.speechRate = value
                          : null,
                    ),
                  ),
                ),
              ),

              ListTile(
                leading: const Icon(Icons.volume_down),
                title: const Text('speech volume'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'speech volume',
                    child: Slider(
                      value: settings.speechVolume,
                      min: 0.0,
                      max: 1.0,
                      divisions: 10,
                      label: '${(settings.speechVolume * 100).round()}%',
                      semanticFormatterCallback: (value) =>
                          '${(value * 100).round()} percent',
                      onChanged: settings.speechEnabled
                          ? (value) => settings.speechVolume = value
                          : null,
                    ),
                  ),
                ),
              ),

              ListTile(
                leading: const Icon(Icons.record_voice_over),
                title: const Text('test speech'),
                subtitle: const Text('plays a short sample'),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: settings.speechEnabled
                      ? () => textToSpeech("Letter eh. Dot 1.")
                      : null,
                  child: const Text('play', semanticsLabel: 'Play test speech'),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}
