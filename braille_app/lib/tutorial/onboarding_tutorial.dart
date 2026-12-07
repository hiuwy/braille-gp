import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/screen_reader.dart';
import 'package:braille_app/core/settings_scope.dart';
import 'package:braille_app/core/tts.dart';

/// One page of the tutorial: what is shown, and what is said when the
/// screen reader is on.
class _TutorialPage {
  final IconData icon;
  final String title;
  final String body;

  const _TutorialPage({
    required this.icon,
    required this.title,
    required this.body,
  });
}

const List<_TutorialPage> _pages = [
  _TutorialPage(
    icon: Icons.settings,
    title: 'Settings and the braille device',
    body:
        'The Settings tab is on the right of the bottom bar. At the top is '
        'the braille device card. It tells you if the physical braille device '
        'is connected. Tap it to search for the device again. '
        'The braille device has six dots, like one braille cell: dots 1, 2 '
        'and 3 on the left, dots 4, 5 and 6 on the right. Raise the dots of '
        'a letter and press Submit on the device. The app tells you if it was '
        'correct. After each answer, lower all six dots before the next one. '
        'Settings also has the screen reader switch, visual options like '
        'theme and text size, and text-to-speech speed and volume.',
  ),
  _TutorialPage(
    icon: Icons.school,
    title: 'Learn tab: play',
    body:
        'The Learn tab, in the middle, is where you play. First choose a '
        'difficulty, words or a sentence, and how many words. Then type each '
        'letter in braille, one at a time. Use the device, or tap the six '
        'dots on screen. Tap Submit to check the letter, and Backspace to go '
        'back one letter. You get points for correct letters, and bonus '
        'points for words with no mistakes. At the end you hear your score '
        'and your words per minute.',
  ),
  _TutorialPage(
    icon: Icons.grid_view,
    title: 'Library: Braille',
    body:
        'The Library tab is on the left of the bottom bar. It has two '
        'sections. The first is Braille: all 26 letters of the braille '
        'alphabet. Tap a letter to hear which dots it uses.',
  ),
  _TutorialPage(
    icon: Icons.abc,
    title: 'Library: Alphabet',
    body:
        'The second section is Alphabet, a letter game. Choose a round of 5, '
        '10, 15 or all 26 letters. Type each letter you hear. Tap Hint to see '
        'its dots, or Finish to end early. At the end you can practise only '
        'the letters you missed.',
  ),
];

/// The first-run tutorial.
///
/// It starts by asking, out loud, whether to turn on the screen reader.
/// Choosing Yes, or double-tapping anywhere, turns it on, and from then on
/// every page is read aloud.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;

  /// True when opened again from Settings rather than on first launch.
  final bool isReplay;

  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.isReplay = false,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const String _question =
      'Welcome to Braille App. Do you want to turn on the screen reader? '
      'It reads everything you tap and guides you through this tutorial. '
      'Double tap anywhere for yes, or tap No.';

  /// -1 is the screen reader question, then one index per [_pages] entry.
  int _index = -1;

  bool get _isQuestion => _index < 0;
  bool get _isLast => _index == _pages.length - 1;

  /// With the screen reader on, a tap on a button already presses it, so
  /// double-tapping a button would move twice. Moves this close together
  /// are treated as one.
  static const Duration _moveCooldown = Duration(milliseconds: 700);
  DateTime _lastMove = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _screenReaderOn => SettingsScope.of(context).screenReaderMode;

  @override
  void initState() {
    super.initState();
    onScreenDoubleTap = _next;
    textToSpeech(_question, force: true);
  }

  @override
  void dispose() {
    if (onScreenDoubleTap == _next) onScreenDoubleTap = null;
    super.dispose();
  }

  /// Whether a move may happen now (see [_moveCooldown]).
  bool _canMove() {
    final now = DateTime.now();
    if (now.difference(_lastMove) < _moveCooldown) return false;
    _lastMove = now;
    return true;
  }

  String _spokenPage(int index) {
    final page = _pages[index];
    final next = index == _pages.length - 1
        ? 'Double tap anywhere to finish the tutorial.'
        : 'Double tap anywhere to continue.';
    return 'Page ${index + 1} of ${_pages.length}. ${page.title}. '
        '${page.body} $next';
  }

  void _answer(bool turnOn) {
    if (!_isQuestion || !_canMove()) return;
    SettingsScope.of(context).screenReaderMode = turnOn;
    setState(() => _index = 0);
    if (!turnOn) {
      stopTextToSpeech();
      return;
    }
    // Turning the reader on makes it announce itself during the next frame.
    // Read the page after that, so the announcement does not cut it off.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _index == 0) {
        textToSpeech(_spokenPage(0), force: true);
      }
    });
  }

  void _goTo(int index) {
    setState(() => _index = index);
    if (_screenReaderOn) {
      textToSpeech(_spokenPage(index), force: true);
    }
  }

  void _next() {
    if (_isQuestion) {
      _answer(true);
      return;
    }
    if (!_canMove()) return;
    if (_isLast) {
      _finish();
    } else {
      _goTo(_index + 1);
    }
  }

  void _back() {
    if (_index > 0 && _canMove()) _goTo(_index - 1);
  }

  void _repeat() {
    textToSpeech(_isQuestion ? _question : _spokenPage(_index), force: true);
  }

  void _finish() {
    if (_screenReaderOn) {
      textToSpeech(
        widget.isReplay
            ? 'Tutorial done. You are back in Settings.'
            : 'Tutorial done. You are on the Learn tab. '
                  'You can turn the screen reader off in Settings.',
        force: true,
      );
    } else {
      stopTextToSpeech();
    }
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final IconData icon;
    final String title;
    final String body;
    if (_isQuestion) {
      icon = Icons.accessibility_new;
      title = 'Turn on the screen reader?';
      body =
          'The screen reader reads everything you tap and guides you through '
          'this tutorial out loud.\n\nDouble tap anywhere for yes.';
    } else {
      final page = _pages[_index];
      icon = page.icon;
      title = page.title;
      body = page.body;
    }

    return Scaffold(
      body: SafeArea(
        // Double taps anywhere are caught by [onScreenDoubleTap].
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Row(
                children: [
                  if (!_isQuestion)
                    Text(
                      '${_index + 1} / ${_pages.length}',
                      style: textTheme.labelLarge,
                    ),
                  const Spacer(),
                  IconButton(
                    onPressed: _repeat,
                    icon: const Icon(Icons.volume_up),
                    tooltip: 'Read this page again',
                  ),
                  if (!_isQuestion)
                    TextButton(
                      onPressed: _finish,
                      child: const Text(
                        'Skip',
                        semanticsLabel: 'Skip the tutorial',
                      ),
                    ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const SizedBox(height: 16),
                      Icon(icon, size: 96, color: scheme.primary),
                      const SizedBox(height: 24),
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: textTheme.headlineSmall,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        body,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_isQuestion)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => _answer(false),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(64),
                        ),
                        child: const Text(
                          'No',
                          semanticsLabel: 'No, keep the screen reader off',
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _answer(true),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(64),
                        ),
                        child: const Text(
                          'Yes',
                          semanticsLabel: 'Yes, turn on the screen reader',
                        ),
                      ),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: _index > 0 ? _back : null,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(64),
                        ),
                        child: const Text('Back'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: FilledButton(
                        onPressed: _next,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(64),
                        ),
                        child: Text(
                          _isLast ? 'Finish' : 'Next',
                          semanticsLabel: _isLast
                              ? 'Finish the tutorial'
                              : 'Next page',
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
