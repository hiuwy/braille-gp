import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:accessibility_tools/accessibility_tools.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_localizations;

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;

import 'package:braille_app/core/tts.dart';
import 'package:braille_app/core/app_settings.dart';
import 'package:braille_app/core/app_theme.dart';
import 'package:braille_app/core/bluetooth.dart';
import 'package:braille_app/core/crash_log.dart';
import 'package:braille_app/core/screen_reader.dart';
import 'package:braille_app/core/settings_scope.dart';
import 'package:braille_app/learn/learn_tab.dart';
import 'package:braille_app/library/library_tab.dart';
import 'package:braille_app/settings/settings_tab.dart';
import 'package:braille_app/tutorial/onboarding_tutorial.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  runAppWithCrashLogging(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final BrailleDevice device = BrailleDevice();
  final AppSettings settings = AppSettings();
  final PageController _pageController = PageController(initialPage: 1);
  final ValueNotifier<int> _selectedIndexNotifier = ValueNotifier<int>(1);

  static const List<String> _pageNames = ['Library', 'Learn', 'Settings'];
  static const TestingToolsConfiguration _testingToolsConfig =
      TestingToolsConfiguration(enabled: false);

  late final CustomSemanticsAction _previousPageAction = CustomSemanticsAction(
    label: 'Previous page',
  );
  late final CustomSemanticsAction _nextPageAction = CustomSemanticsAction(
    label: 'Next page',
  );

  int get _selectedIndex => _selectedIndexNotifier.value;

  bool? _hasSeenTutorial;

  @override
  void initState() {
    super.initState();

    _loadTutorialStatus();

    initTextToSpeech();
    device.start();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _selectedIndexNotifier.dispose();
    settings.dispose();
    device.dispose();
    super.dispose();
  }

  Future<void> _loadTutorialStatus() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      _hasSeenTutorial = prefs.getBool('seen_tutorial') ?? false;
    });
  }

  Future<void> _completeTutorial() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('seen_tutorial', true);

    if (!mounted) return;

    setState(() {
      _hasSeenTutorial = true;
    });
  }

  void _goToPage(int index) {
    if (index < 0 || index >= _pageNames.length) return;

    if ((index - _selectedIndex).abs() > 1) {
      _pageController.jumpToPage(index);
    } else {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _onPageChanged(int index) {
    if (index == _selectedIndex) return;

    _selectedIndexNotifier.value = index;
    HapticFeedback.selectionClick();

    final screenReaderOn = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .accessibleNavigation;

    if (!screenReaderOn) {
      textToSpeech(_pageNames[index]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return ScreenReader(
          enabled: settings.screenReaderMode,
          child: MaterialApp(
            localizationsDelegates: [
              flutter_localizations.GlobalMaterialLocalizations.delegate,
              flutter_localizations.GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [
              Locale('en'),
            ],
            debugShowCheckedModeBanner: false,
            showSemanticsDebugger: settings.screenReaderMode,
            builder: (context, child) {
              final mediaQuery = MediaQuery.of(context);

              Widget app = MediaQuery(
                data: mediaQuery.copyWith(
                  textScaler: TextScaler.linear(
                    mediaQuery.textScaler.scale(1.0) * settings.textScale,
                  ),
                  boldText: mediaQuery.boldText || settings.boldText,
                ),
                child: SettingsScope(settings: settings, child: child!),
              );

              final direction = settings.textDirection;
              if (direction != null) {
                app = Directionality(textDirection: direction, child: app);
              }

              final filter = settings.colorFilter;
              if (filter != null) {
                app = ColorFiltered(colorFilter: filter, child: app);
              }

              return AccessibilityTools(
                testingToolsConfiguration: _testingToolsConfig,
                child: app,
              );
            },
            theme: buildAppTheme(Brightness.light, settings.visualDensity),
            darkTheme: buildAppTheme(Brightness.dark, settings.visualDensity),
            themeMode: settings.themeMode,
            home: _hasSeenTutorial == null
                ? const Scaffold(
                    body: Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Loading',
                      ),
                    ),
                  )
                : !_hasSeenTutorial!
                ? OnboardingScreen(onDone: _completeTutorial)
                : ValueListenableBuilder<int>(
                    valueListenable: _selectedIndexNotifier,
                    builder: (context, selectedIndex, _) {
                      return Scaffold(
                        body: Semantics(
                          container: true,
                          explicitChildNodes: true,
                          label:
                              'Page ${selectedIndex + 1} of ${_pageNames.length}, '
                              '${_pageNames[selectedIndex]}',
                          customSemanticsActions: {
                            _previousPageAction: () =>
                                _goToPage(selectedIndex - 1),
                            _nextPageAction: () => _goToPage(selectedIndex + 1),
                          },
                          child: PageView(
                            controller: _pageController,
                            onPageChanged: _onPageChanged,
                            children: [
                              _KeepAlivePage(child: LibraryTab(device: device)),
                              _KeepAlivePage(
                                child: LearnTab(
                                  device: device,
                                  isActive: selectedIndex == 1,
                                ),
                              ),
                              _KeepAlivePage(
                                child: SettingsTab(
                                  settings: settings,
                                  device: device,
                                ),
                              ),
                            ],
                          ),
                        ),
                        bottomNavigationBar: Semantics(
                          container: true,
                          label: 'Main navigation',
                          child: BottomNavigationBar(
                            currentIndex: selectedIndex,
                            onTap: _goToPage,
                            items: const [
                              BottomNavigationBarItem(
                                icon: Icon(Icons.library_books),
                                label: 'Library',
                                tooltip: 'Library: braille alphabet and letter games',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.school),
                                label: 'Learn',
                                tooltip: 'Learn: type words and sentences in braille',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.settings),
                                label: 'Settings',
                                tooltip: 'Settings: device, visual and speech options',
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  final Widget child;

  const _KeepAlivePage({required this.child});

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
