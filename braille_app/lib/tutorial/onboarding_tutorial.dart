import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/screen_reader.dart';
import 'package:braille_app/core/settings_scope.dart';
import 'package:braille_app/core/tts.dart';

/// The tabs of the real app, mirrored in the small preview.
enum _Tab { library, learn, settings }

/// The parts of the preview that a step can highlight.
enum _Target {
  device,
  screenReader,
  otherOptions,
  replay,
  braille,
  alphabet,
  scores,
  difficulty,
  mode,
  dots,
  points,
}

/// One step of the tour: which tab is shown, what is highlighted, and what
/// is shown and said about it.
class _Step {
  final _Tab tab;
  final _Target target;
  final IconData icon;
  final String title;
  final String body;

  const _Step({
    required this.tab,
    required this.target,
    required this.icon,
    required this.title,
    required this.body,
  });
}

const List<_Step> _steps = [
  // Settings
  _Step(
    tab: _Tab.settings,
    target: _Target.device,
    icon: Icons.bluetooth_searching,
    title: 'Braille device',
    body:
        'This is the Settings tab, on the right of the bottom bar. The top '
        'card tells you if your braille device is connected by Bluetooth. '
        'Tap it to search for the device again.',
  ),
  _Step(
    tab: _Tab.settings,
    target: _Target.screenReader,
    icon: Icons.accessibility_new,
    title: 'Screen reader',
    body:
        'This switch turns the screen reader on or off. When it is on, the '
        'app reads out everything you tap.',
  ),
  _Step(
    tab: _Tab.settings,
    target: _Target.otherOptions,
    icon: Icons.tune,
    title: 'Other options',
    body:
        'Theme and text size change how the app looks. Speech speed and '
        'volume change how it sounds.',
  ),

  // Library
  _Step(
    tab: _Tab.library,
    target: _Target.braille,
    icon: Icons.collections_bookmark_outlined,
    title: 'Braille Board',
    body:
        'The Library tab is on the left. Braille Board shows all 26 letters. '
        'Tap a letter to hear which dots it uses.',
  ),
  _Step(
    tab: _Tab.library,
    target: _Target.alphabet,
    icon: Icons.videogame_asset_outlined,
    title: 'Alphabet Practice',
    body:
        'Practise single letters. Choose a round of 5, 10, 15 or all 26 '
        'letters, then type each letter you hear. Hint shows its dots and '
        'Finish ends the round early.',
  ),
  _Step(
    tab: _Tab.library,
    target: _Target.scores,
    icon: Icons.emoji_events_outlined,
    title: 'Scores & Progress',
    body:
        'See your past scores, your personal bests and how your learning is '
        'going.',
  ),

  // Learn
  _Step(
    tab: _Tab.learn,
    target: _Target.difficulty,
    icon: Icons.bar_chart,
    title: 'Difficulty',
    body:
        'The Learn tab, in the middle, is where you play. First choose a '
        'difficulty to set how challenging the game is.',
  ),
  _Step(
    tab: _Tab.learn,
    target: _Target.mode,
    icon: Icons.short_text,
    title: 'Words or sentence',
    body:
        'Choose single words or a whole sentence, then how many words you '
        'want to play.',
  ),
  _Step(
    tab: _Tab.learn,
    target: _Target.dots,
    icon: Icons.touch_app,
    title: 'The six dots',
    body:
        'Type each letter in braille, one at a time. Dots 1, 2 and 3 are on '
        'the left, dots 4, 5 and 6 on the right. Use the device or tap the '
        'dots on screen. Tap Submit to check the letter, or Backspace to go '
        'back one. On the device, lower all six dots after each answer.',
  ),
  _Step(
    tab: _Tab.learn,
    target: _Target.points,
    icon: Icons.star_outline,
    title: 'Points',
    body:
        'Each correct letter gives you points, and words with no mistakes '
        'give bonus points. At the end you hear your score and your words '
        'per minute.',
  ),

  // Replay
  _Step(
    tab: _Tab.settings,
    target: _Target.replay,
    icon: Icons.replay,
    title: 'Replay this tutorial',
    body:
        'You can watch this tutorial again at any time. Open Settings and '
        'tap Replay tutorial.',
  ),
];

/// The first-run tutorial.
///
/// It starts by asking, out loud, whether to turn on the screen reader.
/// Choosing Yes, or double-tapping anywhere, turns it on, and from then on
/// every step is read aloud.
///
/// After that, a small preview of the app opens the right tab for each step,
/// dims everything else and highlights the part being explained.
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

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const String _question =
      'Welcome to Braille App. Do you want to turn on the screen reader? '
      'It reads everything you tap and guides you through this tutorial. '
      'Double tap anywhere for yes, or tap No.';

  /// -1 is the screen reader question, then one index per [_steps] entry.
  int _index = -1;

  /// Whether the tutorial reads itself aloud. This is the app's own
  /// "speech feedback" setting (Settings > Text-to-Speech), so the tutorial
  /// starts the way that switch is, and the sound button changes the same
  /// switch. It does not depend on the screen reader.
  bool get _ttsOn => SettingsScope.of(context).speechEnabled;

  bool get _isQuestion => _index < 0;
  bool get _isLast => _index == _steps.length - 1;

  /// With the screen reader on, a tap on a button already presses it, so
  /// double-tapping a button would move twice. Moves this close together
  /// are treated as one.
  static const Duration _moveCooldown = Duration(milliseconds: 700);
  DateTime _lastMove = DateTime.fromMillisecondsSinceEpoch(0);

  /// Drives the pulsing glow around the highlighted part.
  late final AnimationController _pulse;

  bool get _screenReaderOn => SettingsScope.of(context).screenReaderMode;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    onScreenDoubleTap = _next;
    // The speech setting is read from the context, which is not ready yet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isQuestion) _speak(_question);
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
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

  /// The only way this screen speaks. While the voice is off it does
  /// nothing, so nothing can be pronounced by accident.
  void _speak(String text) {
    if (_ttsOn) textToSpeech(text, force: true);
  }

  String _spokenStep(int index) {
    final step = _steps[index];
    final next = index == _steps.length - 1
        ? 'Double tap anywhere to finish the tutorial.'
        : 'Double tap anywhere to continue.';
    return 'Step ${index + 1} of ${_steps.length}. ${step.title}. '
        '${step.body} $next';
  }

  void _answer(bool turnOn) {
    if (!_isQuestion || !_canMove()) return;
    SettingsScope.of(context).screenReaderMode = turnOn;
    setState(() => _index = 0);
    // Turning the reader on makes it announce itself during the next frame.
    // Read the step after that, so the announcement does not cut it off.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _index == 0 && _ttsOn) {
        _speak(_spokenStep(0));
      }
    });
  }

  void _goTo(int index) {
    setState(() => _index = index);
    _speak(_spokenStep(index));
  }

  /// The sound button: stops the voice, or turns it back on and reads the
  /// current page again.
  void _toggleTts() {
    final settings = SettingsScope.of(context);
    setState(() => settings.speechEnabled = !settings.speechEnabled);
    if (settings.speechEnabled) {
      _repeat();
    } else {
      stopTextToSpeech();
    }
  }

  /// The small button next to the sound button: turns the app's screen
  /// reader on or off.
  void _toggleScreenReader() {
    final settings = SettingsScope.of(context);
    setState(() => settings.screenReaderMode = !settings.screenReaderMode);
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
    _speak(_isQuestion ? _question : _spokenStep(_index));
  }

  void _finish() {
    if (_ttsOn) {
      _speak(
        widget.isReplay
            ? 'Tutorial done. You are back in Settings.'
            : _screenReaderOn
            ? 'Tutorial done. You are on the Learn tab. '
                  'You can turn the screen reader off in Settings.'
            : 'Tutorial done. You are on the Learn tab.',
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

    return Scaffold(
      body: SafeArea(
        // Double taps anywhere are caught by [onScreenDoubleTap].
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            children: [
              _buildTopBar(textTheme),
              const SizedBox(height: 8),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _isQuestion
                      ? _buildQuestion(scheme, textTheme)
                      : _buildTour(scheme),
                ),
              ),
              const SizedBox(height: 16),
              _buildButtons(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(TextTheme textTheme) {
    return Row(
      children: [
        if (!_isQuestion)
          Text(
            '${_index + 1} / ${_steps.length}',
            style: textTheme.labelLarge,
          ),
        const Spacer(),
        if (_ttsOn)
          IconButton(
            onPressed: _repeat,
            icon: const Icon(Icons.replay),
            tooltip: 'Read this page again',
          ),
        IconButton.filledTonal(
          onPressed: _toggleTts,
          isSelected: _ttsOn,
          icon: const Icon(Icons.volume_off),
          selectedIcon: const Icon(Icons.volume_up),
          tooltip: _ttsOn
              ? 'Turn the tutorial voice off'
              : 'Turn the tutorial voice on',
        ),
        const SizedBox(width: 4),
        IconButton.filledTonal(
          onPressed: _toggleScreenReader,
          isSelected: _screenReaderOn,
          icon: const Icon(Icons.accessibility_new_outlined),
          selectedIcon: const Icon(Icons.accessibility_new),
          tooltip: _screenReaderOn
              ? 'Turn the screen reader off'
              : 'Turn the screen reader on',
        ),
        if (!_isQuestion)
          TextButton(
            onPressed: _finish,
            child: const Text('Skip', semanticsLabel: 'Skip the tutorial'),
          ),
      ],
    );
  }

  Widget _buildQuestion(ColorScheme scheme, TextTheme textTheme) {
    return Center(
      key: const ValueKey('question'),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.accessibility_new,
                size: 88,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 28),
            Semantics(
              header: true,
              child: Text(
                'Turn on the screen reader?',
                textAlign: TextAlign.center,
                style: textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'The screen reader reads everything you tap and guides you '
              'through this tutorial out loud.',
              textAlign: TextAlign.center,
              style: textTheme.bodyLarge,
            ),
            const SizedBox(height: 12),
            Text(
              'Double tap anywhere for yes.',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTour(ColorScheme scheme) {
    final step = _steps[_index];
    return Column(
      key: const ValueKey('tour'),
      children: [
        Expanded(
          flex: 5,
          child: Center(
            // The preview is only visual; the caption carries the meaning.
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.contain,
                child: _PhoneFrame(
                  child: _MockApp(
                    tab: step.tab,
                    target: step.target,
                    pulse: _pulse,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          flex: 4,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _Caption(key: ValueKey(_index), step: step),
          ),
        ),
      ],
    );
  }

  Widget _buildButtons() {
    const size = Size.fromHeight(64);
    if (_isQuestion) {
      return Row(
        children: [
          Expanded(
            child: FilledButton.tonal(
              onPressed: () => _answer(false),
              style: FilledButton.styleFrom(minimumSize: size),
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
              style: FilledButton.styleFrom(minimumSize: size),
              child: const Text(
                'Yes',
                semanticsLabel: 'Yes, turn on the screen reader',
              ),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonal(
            onPressed: _index > 0 ? _back : null,
            style: FilledButton.styleFrom(minimumSize: size),
            child: const Text('Back', semanticsLabel: 'Previous step'),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: FilledButton(
            onPressed: _next,
            style: FilledButton.styleFrom(minimumSize: size),
            child: Text(
              _isLast ? 'Finish' : 'Next',
              semanticsLabel: _isLast ? 'Finish the tutorial' : 'Next step',
            ),
          ),
        ),
      ],
    );
  }
}

// =========================================================================
// Caption under the preview
// =========================================================================

class _Caption extends StatelessWidget {
  final _Step step;

  const _Caption({super.key, required this.step});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(24),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(step.icon, color: scheme.primary, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(step.title, style: textTheme.titleLarge),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(step.body, style: textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// Small preview of the app
// =========================================================================

class _PhoneFrame extends StatelessWidget {
  final Widget child;

  const _PhoneFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 320,
      height: 470,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: scheme.outline,
        borderRadius: BorderRadius.circular(34),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: ColoredBox(color: scheme.surface, child: child),
      ),
    );
  }
}

/// Wraps one part of the preview. While a step runs, everything but its
/// target is dimmed, and the target gets a pulsing outline.
class _Spot extends StatelessWidget {
  final _Target id;
  final _Target current;
  final Animation<double> pulse;
  final Widget child;

  const _Spot({
    required this.id,
    required this.current,
    required this.pulse,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final active = id == current;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: active ? 1 : 0.3,
      child: AnimatedBuilder(
        animation: pulse,
        child: child,
        builder: (context, child) {
          final t = Curves.easeInOut.transform(pulse.value);
          return DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: active ? Border.all(color: color, width: 3) : null,
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.20 + 0.30 * t),
                        blurRadius: 8 + 14 * t,
                        spreadRadius: 1 + 3 * t,
                      ),
                    ]
                  : null,
            ),
            child: child,
          );
        },
      ),
    );
  }
}

/// A fake, non-interactive copy of the app.
class _MockApp extends StatelessWidget {
  final _Tab tab;
  final _Target target;
  final Animation<double> pulse;

  const _MockApp({
    required this.tab,
    required this.target,
    required this.pulse,
  });

  Widget _spot(_Target id, Widget child) =>
      _Spot(id: id, current: target, pulse: pulse, child: child);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final title = switch (tab) {
      _Tab.library => 'Library',
      _Tab.learn => 'Learn',
      _Tab.settings => 'Settings',
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(title, style: textTheme.titleLarge),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Padding(
              key: ValueKey(tab),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: switch (tab) {
                _Tab.library => _library(context),
                _Tab.learn => _learn(context),
                _Tab.settings => _settings(context),
              },
            ),
          ),
        ),
        _bottomBar(context),
      ],
    );
  }

  // --- bottom bar (always the same; only the current tab changes) -------

  Widget _bottomBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget item(_Tab t, IconData icon, String label) {
      final selected = tab == t;
      return Expanded(
        child: Container(
          margin: const EdgeInsets.all(6),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected ? scheme.secondaryContainer : null,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24),
              Text(label, style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ),
      );
    }

    return Container(
      color: scheme.surfaceContainer,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          item(_Tab.library, Icons.collections_bookmark_outlined, 'Library'),
          item(_Tab.learn, Icons.school, 'Learn'),
          item(_Tab.settings, Icons.settings, 'Settings'),
        ],
      ),
    );
  }

  // --- shared bits ------------------------------------------------------

  BoxDecoration _card(ColorScheme scheme, {Color? color}) => BoxDecoration(
    color: color ?? scheme.surfaceContainerHighest,
    borderRadius: BorderRadius.circular(16),
  );

  Widget _row(
    BuildContext context,
    IconData icon,
    String label, {
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          trailing ?? const Icon(Icons.chevron_right),
        ],
      ),
    );
  }

  Widget _chips(BuildContext context, List<String> labels, int selected) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Container(
              margin: EdgeInsets.only(right: i == labels.length - 1 ? 0 : 6),
              padding: const EdgeInsets.symmetric(vertical: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: i == selected ? scheme.primary : scheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                labels[i],
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: i == selected ? scheme.onPrimary : null,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // --- settings tab -----------------------------------------------------

  Widget _settings(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        _spot(
          _Target.device,
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _card(scheme, color: scheme.primaryContainer),
            child: Row(
              children: [
                Icon(
                  Icons.bluetooth_connected,
                  color: scheme.onPrimaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Braille device', style: textTheme.titleSmall),
                      Text('Connected', style: textTheme.bodySmall),
                    ],
                  ),
                ),
                const Icon(Icons.refresh),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _spot(
          _Target.screenReader,
          Container(
            decoration: _card(scheme),
            child: _row(
              context,
              Icons.accessibility_new,
              'Screen reader',
              trailing: const Switch(value: true, onChanged: null),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _spot(
          _Target.otherOptions,
          Container(
            decoration: _card(scheme),
            child: Column(
              children: [
                _row(context, Icons.palette, 'Theme and text size'),
                _row(context, Icons.record_voice_over, 'Speech speed, volume'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _spot(
          _Target.replay,
          Container(
            decoration: _card(scheme),
            child: _row(context, Icons.replay, 'Replay tutorial'),
          ),
        ),
      ],
    );
  }

  // --- library tab ------------------------------------------------------

  Widget _library(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    Widget tile(IconData icon, String title, String subtitle) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _card(scheme),
      child: Row(
        children: [
          Icon(icon, size: 36, color: scheme.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleMedium),
                Text(subtitle, style: textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      children: [
        _spot(
          _Target.braille,
          tile(
            Icons.collections_bookmark_outlined,
            'Braille Board',
            'all 26 letters, tap to hear the dots of a letter',
          ),
        ),
        const SizedBox(height: 12),
        _spot(
          _Target.alphabet,
          tile(
            Icons.videogame_asset_outlined,
            'Alphabet Practice',
            'practise single letters and see your results',
          ),
        ),
        const SizedBox(height: 12),
        _spot(
          _Target.scores,
          tile(
            Icons.emoji_events_outlined,
            'Scores & Progress',
            'view past scores and personal bests',
          ),
        ),
      ],
    );
  }

  // --- learn tab --------------------------------------------------------

  Widget _learn(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        _spot(
          _Target.difficulty,
          Container(
            padding: const EdgeInsets.all(12),
            decoration: _card(scheme),
            child: _chips(context, ['Easy', 'Medium', 'Hard'], 0),
          ),
        ),
        const SizedBox(height: 10),
        _spot(
          _Target.mode,
          Container(
            padding: const EdgeInsets.all(12),
            decoration: _card(scheme),
            child: _chips(context, ['Words', 'Sentence', '5 words'], 0),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _spot(
            _Target.dots,
            Container(
              width: double.infinity,
              decoration: _card(scheme),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _BrailleCell(raised: {1, 2, 5}, dot: 24, gap: 10),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Backspace',
                              style: textTheme.labelMedium,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Submit',
                              style: textTheme.labelMedium?.copyWith(
                                color: scheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _spot(
          _Target.points,
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            decoration: _card(scheme, color: scheme.tertiaryContainer),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Score 120', style: textTheme.titleSmall),
                Text('24 words/min', style: textTheme.titleSmall),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

// =========================================================================
// Braille cell drawing
// =========================================================================

/// Six dots in two columns: 1, 2, 3 on the left and 4, 5, 6 on the right.
/// Dots in [raised] are filled.
class _BrailleCell extends StatelessWidget {
  final Set<int> raised;
  final double dot;
  final double gap;

  const _BrailleCell({
    required this.raised,
    required this.dot,
    required this.gap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget one(int n) => Container(
      width: dot,
      height: dot,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: raised.contains(n) ? scheme.primary : Colors.transparent,
        border: Border.all(
          color: raised.contains(n) ? scheme.primary : scheme.outline,
          width: 2,
        ),
      ),
    );

    Widget column(List<int> dots) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < dots.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          one(dots[i]),
        ],
      ],
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        column([1, 2, 3]),
        SizedBox(width: gap),
        column([4, 5, 6]),
      ],
    );
  }
}