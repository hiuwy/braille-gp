
import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/app_settings.dart';
import 'package:braille_app/settings/settings_widgets.dart';

class VisualSettingsPage extends StatelessWidget {
  final AppSettings settings;

  const VisualSettingsPage({super.key, required this.settings});

  static const Map<ColorMode, String> _colorModeNames = {
    ColorMode.none: 'none',
    ColorMode.protanopia: 'protanopia (red)',
    ColorMode.deuteranopia: 'deuteranopia (green)',
    ColorMode.tritanopia: 'tritanopia (blue)',
    ColorMode.inverted: 'inverted colors',
    ColorMode.grayscale: 'grayscale',
  };

  static const Map<DensityOption, String> _densityNames = {
    DensityOption.comfortable: 'comfortable',
    DensityOption.standard: 'standard',
    DensityOption.compact: 'compact',
  };

  Widget _dropdownItemText(String text) {
    return Text(text, overflow: TextOverflow.ellipsis);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('visual')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: dividedTiles(context, [
              SwitchListTile(
                title: const Text('dark mode'),
                secondary: Icon(
                  settings.themeMode == ThemeMode.dark
                      ? Icons.dark_mode
                      : Icons.light_mode,
                ),
                value: settings.themeMode == ThemeMode.dark,
                onChanged: (value) {
                  settings.themeMode = value ? ThemeMode.dark : ThemeMode.light;
                },
              ),

              ListTile(
                leading: const Icon(Icons.text_fields),
                title: const Text('text size'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'text size',
                    child: Slider(
                      value: settings.textScale,
                      min: 1.0,
                      max: 2.0,
                      divisions: 4,
                      label: '${(settings.textScale * 100).round()}%',
                      semanticFormatterCallback: (value) =>
                          '${(value * 100).round()} percent',
                      onChanged: (value) => settings.textScale = value,
                    ),
                  ),
                ),
              ),

              SwitchListTile(
                title: const Text('bold text'),
                secondary: const Icon(Icons.format_bold),
                value: settings.boldText,
                onChanged: (value) => settings.boldText = value,
              ),

              SwitchListTile(
                title: const Text('icon buttons'),
                subtitle: const Text(
                  'show actions as icons instead of text',
                ),
                secondary: const Icon(Icons.smart_button),
                value: settings.iconButtons,
                onChanged: (value) => settings.iconButtons = value,
              ),

              ListTile(
                leading: const Icon(Icons.density_medium),
                title: const Text('density'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'density',
                    child: DropdownButton<DensityOption>(
                      isExpanded: true,
                      value: settings.density,
                      onChanged: (value) {
                        if (value != null) settings.density = value;
                      },
                      items: [
                        for (final entry in _densityNames.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: _dropdownItemText(entry.value),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              ListTile(
                leading: const Icon(Icons.palette),
                title: const Text('color mode'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'color mode',
                    child: DropdownButton<ColorMode>(
                      isExpanded: true,
                      value: settings.colorMode,
                      onChanged: (value) {
                        if (value != null) settings.colorMode = value;
                      },
                      items: [
                        for (final entry in _colorModeNames.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: _dropdownItemText(entry.value),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}
