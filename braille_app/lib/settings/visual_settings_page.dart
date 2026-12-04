import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/app_settings.dart';
import 'package:braille_app/settings/settings_widgets.dart';

class VisualSettingsPage extends StatelessWidget {
  final AppSettings settings;

  const VisualSettingsPage({super.key, required this.settings});

  static const Map<ColorMode, String> _colorModeNames = {
    ColorMode.none: 'None',
    ColorMode.protanopia: 'Protanopia (Red)',
    ColorMode.deuteranopia: 'Deuteranopia (Green)',
    ColorMode.tritanopia: 'Tritanopia (Blue)',
    ColorMode.inverted: 'Inverted Colors',
    ColorMode.grayscale: 'Grayscale',
  };

  static const Map<DensityOption, String> _densityNames = {
    DensityOption.comfortable: 'Comfortable',
    DensityOption.standard: 'Standard',
    DensityOption.compact: 'Compact',
  };

  static const Map<DirectionOption, String> _directionNames = {
    DirectionOption.auto: 'Automatic',
    DirectionOption.ltr: 'Left to Right',
    DirectionOption.rtl: 'Right to Left',
  };

  Widget _dropdownItemText(String text) {
    return Text(text, overflow: TextOverflow.ellipsis);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Visual')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: dividedTiles(context, [
              SwitchListTile(
                title: const Text('Dark Mode'),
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
                title: const Text('Text Size'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'Text Size',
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
                title: const Text('Bold Text'),
                secondary: const Icon(Icons.format_bold),
                value: settings.boldText,
                onChanged: (value) => settings.boldText = value,
              ),

              SwitchListTile(
                title: const Text('Icon Buttons'),
                subtitle: const Text('Show actions as icons instead of text'),
                secondary: const Icon(Icons.smart_button),
                value: settings.iconButtons,
                onChanged: (value) => settings.iconButtons = value,
              ),

              ListTile(
                leading: const Icon(Icons.format_textdirection_l_to_r),
                title: const Text('Text Direction'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'Text Direction',
                    child: DropdownButton<DirectionOption>(
                      isExpanded: true,
                      value: settings.direction,
                      onChanged: (value) {
                        if (value != null) settings.direction = value;
                      },
                      items: [
                        for (final entry in _directionNames.entries)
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
                leading: const Icon(Icons.density_medium),
                title: const Text('Density'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'Density',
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
                title: const Text('Color Mode'),
                subtitle: MergeSemantics(
                  child: Semantics(
                    label: 'Color Mode',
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
