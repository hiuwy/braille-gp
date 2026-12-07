
import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/tts.dart';
import 'package:braille_app/core/app_theme.dart';
import 'package:braille_app/core/bluetooth.dart';
import 'package:braille_app/learn/learn_tab.dart';
import 'package:braille_app/shared/action_button.dart';
import 'package:braille_app/shared/config_row.dart';
import 'package:braille_app/shared/device_status_banner.dart';
import 'package:braille_app/shared/dot_grid.dart';
import 'package:braille_app/library/scores_page.dart';

class AlphabetGamePage extends StatefulWidget {
  final BrailleDevice device;

  const AlphabetGamePage({super.key, required this.device});

  @override
  State<AlphabetGamePage> createState() => _AlphabetGamePageState();
}

class _AlphabetGamePageState extends State<AlphabetGamePage> {
  StreamSubscription<int>? pressSubscription;
  final Random random = Random();

  static const List<int> roundSizes = [5, 10, 15, 26];

  bool started = false;
  int roundSize = 10;

  List<int> order = [];
  int position = 0;
  int score = 0;
  List<int> missed = [];
  bool missedThisLetter = false;
  bool finished = false;
  bool endedEarly = false;
  bool? lastCorrect;

  Set<int> pressedButtons = {};
  String feedback = "";
  bool revealed = false;

  bool get _hasActiveLetter =>
      started && !finished && order.isNotEmpty && position < order.length;

  int get letterIndex => order[position];
  int get total => order.length;
  int get answered => position + (missedThisLetter ? 1 : 0);

  String _letterName(int index) =>
      String.fromCharCode('a'.codeUnitAt(0) + index);

  String get letter => _letterName(letterIndex);

  String get spokenLetter => BrailleAlphabet.spokenLetter(letter);

  String get dotsDescription => BrailleAlphabet.describeDots(letterIndex);

  Set<int> get correctDots {
    final code = BrailleAlphabet.getCurrentLetterCode(letterIndex);
    return {
      for (int i = 0; i < 6; i++)
        if ((code & (1 << i)) != 0) 1 << i,
    };
  }

  @override
  void initState() {
    super.initState();

    pressSubscription = widget.device.onPress.listen(submit);
  }

  @override
  void dispose() {
    pressSubscription?.cancel();
    super.dispose();
  }

  void _resetRound(List<int> letters) {
    order = List<int>.from(letters)..shuffle(random);
    position = 0;
    score = 0;
    missed = [];
    missedThisLetter = false;
    finished = false;
    endedEarly = false;
    lastCorrect = null;
    revealed = false;
    pressedButtons.clear();
    feedback = "";
  }

  Future<void> _saveRoundScore() async {
    final totalAnswered = answered;

    if (totalAnswered == 0) return;

    final correctAnswers = score;
    final wrongAnswers = totalAnswered - score;
    final accuracy = (correctAnswers / totalAnswered) * 100;

    try {
      await ScoreStorage.saveScore(
        ScoreRecord(
          score: score,
          accuracy: accuracy,
          wpm: 0,
          difficulty: 'alphabet',
          mode: 'alphabet quiz ($roundSize letters)',
          correctAnswers: correctAnswers,
          wrongAnswers: wrongAnswers,
          date: DateTime.now(),
        ),
      );
    } catch (e) {
      debugPrint('failed to save alphabet score: $e');
    }
  }

  void startRound() {
    final pool = List<int>.generate(26, (i) => i)..shuffle(random);

    setState(() {
      _resetRound(pool.take(roundSize).toList());
      started = true;
    });

    textToSpeech("letter $spokenLetter");
  }

  void _startNewRound(List<int> letters) {
    setState(() => _resetRound(letters));
    textToSpeech("letter $spokenLetter");
  }

  void changeSetup() {
    setState(() {
      started = false;
      finished = false;
      pressedButtons.clear();
    });
  }

  void _markMissedAndReveal() {
    if (!missedThisLetter) {
      missed.add(letterIndex);
      missedThisLetter = true;
    }
    revealed = true;
  }

  void _speakResults() {
    if (answered == 0) {
      textToSpeech("round finished. no letters answered.");
      return;
    }

    final intro = endedEarly ? "round finished early." : "round complete.";
    final summary = "$intro you got $score out of $answered.";

    if (missed.isEmpty) {
      textToSpeech("$summary perfect!");
    } else {
      final names = missed
          .map((i) => BrailleAlphabet.spokenNames[i])
          .join(", ");
      textToSpeech("$summary letters to practise: $names.");
    }
  }

  void submit([int? received]) {
    if (!_hasActiveLetter) return;

    final value =
        received ?? pressedButtons.fold<int>(0, (sum, dot) => sum + dot);

    final correct =
        value == BrailleAlphabet.getCurrentLetterCode(letterIndex);

    final lowerDots = received != null ? " lower all dots." : "";

    if (correct) {
      setState(() {
        if (!missedThisLetter) score++;

        feedback = "correct!";
        lastCorrect = true;
        missedThisLetter = false;
        revealed = false;
        pressedButtons.clear();
        position++;

        if (position >= total) {
          finished = true;
        }
      });

      if (finished) {
        _saveRoundScore();
        _speakResults();
      } else {
        textToSpeech("correct.$lowerDots next, letter $spokenLetter");
      }
    } else {
      setState(() {
        _markMissedAndReveal();
        feedback = "wrong. try again";
        lastCorrect = false;
        pressedButtons.clear();
      });

      textToSpeech(
        "wrong.$lowerDots letter $spokenLetter is $dotsDescription. try again.",
      );
    }

    if (received != null) {
      widget.device.sendBrailleResult(correct);
    }
  }

  void useHint() {
    if (!_hasActiveLetter) return;

    setState(() {
      _markMissedAndReveal();
      lastCorrect = null;
    });

    textToSpeech("letter $spokenLetter is $dotsDescription.");
  }

  Future<void> confirmFinish() async {
    final shouldFinish = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('finish round?'),
        content: Text(
          'you have answered $answered of $total letters. '
          'the rest will not be counted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('keep playing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('finish'),
          ),
        ],
      ),
    );

    if (shouldFinish == true && mounted && !finished) {
      setState(() {
        finished = true;
        endedEarly = true;
        pressedButtons.clear();
      });

      _saveRoundScore();
      _speakResults();
    }
  }

  void toggleDot(int dotBinaryValue) {
    setState(() {
      if (pressedButtons.contains(dotBinaryValue)) {
        pressedButtons.remove(dotBinaryValue);
      } else {
        pressedButtons.add(dotBinaryValue);
      }
    });
  }

  Widget _buildStart() {
    return Scaffold(
      appBar: AppBar(title: const Text('alphabet practice')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'choose how many letters to practise',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 16),
                ConfigRow(
                  label: 'letters',
                  options: [for (final size in roundSizes) '$size'],
                  selected: roundSizes.indexOf(roundSize),
                  onSelected: (i) => setState(() => roundSize = roundSizes[i]),
                ),
                const SizedBox(height: 32),
                ActionButton(
                  icon: Icons.play_arrow,
                  label: 'start',
                  hint: 'starts a round of $roundSize random letters',
                  primary: true,
                  onPressed: startRound,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResults() {
    final scheme = Theme.of(context).colorScheme;

    final missedNames = missed.map(_letterName).join(", ");

    final title = endedEarly ? 'round finished' : 'round complete';

    return Scaffold(
      appBar: AppBar(title: const Text('Alphabet Practice')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),

              const SizedBox(height: 16),

              if (answered == 0)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'no letters answered',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                )
              else ...[
                Semantics(
                  liveRegion: true,
                  label: 'score $score out of $answered',
                  excludeSemantics: true,
                  child: Text(
                    '$score / $answered',
                    style: TextStyle(
                      fontFamily: monoFont,
                      fontSize: 72,
                      fontWeight: FontWeight.bold,
                      color: scheme.primary,
                    ),
                  ),
                ),

                if (endedEarly) ...[
                  const SizedBox(height: 8),
                  Text(
                    'finished early: $answered of $total letters answered',
                    textAlign: TextAlign.center,
                  ),
                ],

                const SizedBox(height: 16),

                Semantics(
                  label: missed.isEmpty
                      ? 'perfect, no mistakes!'
                      : 'letters to practise: ${missed.map((i) => BrailleAlphabet.spokenNames[i]).join(', ')}',
                  excludeSemantics: true,
                  child: Text(
                    missed.isEmpty
                        ? 'perfect, no mistakes!'
                        : 'letters to practise:\n$missedNames',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],

              const SizedBox(height: 32),

              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  ActionButton(
                    icon: Icons.replay,
                    label: 'play again',
                    hint: 'starts a new round with $roundSize letters',
                    primary: true,
                    onPressed: startRound,
                  ),
                  ActionButton(
                    icon: Icons.tune,
                    label: 'change round',
                    hint: 'goes back to choose how many letters',
                    onPressed: changeSetup,
                  ),
                  if (missed.isNotEmpty)
                    ActionButton(
                      icon: Icons.track_changes,
                      label: 'practise missed',
                      hint: 'starts a round with only the letters you missed',
                      onPressed: () => _startNewRound(missed),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGame() {
    final scheme = Theme.of(context).colorScheme;

    final result = lastCorrect;
    final Color feedbackColor;

    if (result == null) {
      feedbackColor = scheme.onSurfaceVariant;
    } else if (result) {
      feedbackColor = scheme.primary;
    } else {
      feedbackColor = scheme.error;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('alphabet')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DeviceStatusBanner(device: widget.device),
              Semantics(
                label: 'letter ${position + 1} of $total',
                excludeSemantics: true,
                child: Text(
                  '${position + 1} / $total',
                  style: TextStyle(
                    fontFamily: monoFont,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: scheme.primary,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              Semantics(
                label: revealed
                    ? 'type letter $spokenLetter. it is $dotsDescription'
                    : 'type letter $spokenLetter',
                excludeSemantics: true,
                child: Text(
                  letter,
                  style: TextStyle(
                    fontFamily: monoFont,
                    fontSize: 96,
                    fontWeight: FontWeight.bold,
                    color: scheme.onSurface,
                  ),
                ),
              ),

              const SizedBox(height: 8),

              Semantics(
                liveRegion: true,
                child: Text(
                  feedback.isEmpty ? ' ' : feedback,
                  style: TextStyle(
                    fontFamily: monoFont,
                    fontSize: 16,
                    color: feedbackColor,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              DotGrid(
                pressed: pressedButtons,
                highlighted: revealed ? correctDots : <int>{},
                onTap: toggleDot,
              ),

              const SizedBox(height: 24),

              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ActionButton(
                        icon: Icons.lightbulb_outline,
                        label: 'hint',
                        hint:
                            'shows and says the dots of this letter. '
                            'the letter counts as missed',
                        onPressed: useHint,
                      ),
                      const SizedBox(width: 12),
                      ActionButton(
                        icon: Icons.check,
                        label: 'submit',
                        hint: 'checks the dots you raised against the letter',
                        primary: true,
                        onPressed: submit,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ActionButton(
                    icon: Icons.flag_outlined,
                    label: 'finish',
                    hint: 'ends the round early and shows your score',
                    onPressed: confirmFinish,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!started) return _buildStart();
    if (finished) return _buildResults();
    return _buildGame();
  }
}
