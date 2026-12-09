import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:braille_app/core/tts.dart';
import 'package:braille_app/core/app_theme.dart';
import 'package:braille_app/core/bluetooth.dart';
import 'package:braille_app/core/settings_scope.dart';
import 'package:braille_app/shared/action_button.dart';
import 'package:braille_app/shared/config_row.dart';
import 'package:braille_app/shared/device_status_banner.dart';
import 'package:braille_app/shared/dot_grid.dart';
import 'package:braille_app/library/scores_page.dart';

class BrailleAlphabet {
  static const List<int> binaryLetterSums = [
    1,
    3,
    9,
    25,
    17,
    11,
    27,
    19,
    10,
    26,
    5,
    7,
    13,
    29,
    21,
    15,
    31,
    23,
    14,
    30,
    37,
    39,
    58,
    45,
    61,
    53,
  ];

  static int getCurrentLetterCode(int letterCode) {
    return binaryLetterSums[letterCode];
  }

  static List<int> dotNumbers(int letterIndex) {
    final code = binaryLetterSums[letterIndex];
    return [
      for (int i = 0; i < 6; i++)
        if ((code & (1 << i)) != 0) i + 1,
    ];
  }

  static String describeDots(int letterIndex) {
    final numbers = dotNumbers(letterIndex);

    if (numbers.length == 1) return "dot ${numbers.first}";

    final allButLast = numbers.sublist(0, numbers.length - 1).join(", ");
    // The commas make the speech engine pause briefly between dot numbers.
    return "dots $allButLast, and ${numbers.last}";
  }

  // How the speech engine should say each letter name. Most letters are
  // written as capitals, which the engine reads as letter names. "A" and "I"
  // would be read as the words "a" and "I" mid-sentence, so they are spelled
  // out ("eh", "eye"). Checked against the Piper/espeak phonemes.
  static const List<String> spokenNames = [
    "eh",
    "B",
    "C",
    "D",
    "E",
    "F",
    "G",
    "H",
    "eye",
    "J",
    "K",
    "L",
    "M",
    "N",
    "O",
    "P",
    "Q",
    "R",
    "S",
    "T",
    "U",
    "V",
    "W",
    "X",
    "Y",
    "Z",
  ];

  static String spokenLetter(String letter) {
    final index = letter.toLowerCase().codeUnitAt(0) - 'a'.codeUnitAt(0);

    if (index < 0 || index >= spokenNames.length) return letter;
    return spokenNames[index];
  }
}

class _DifficultyConfig {
  final int perLetter;
  final int cleanWordMultiplier;
  final int cleanExerciseMultiplier;

  const _DifficultyConfig({
    required this.perLetter,
    required this.cleanWordMultiplier,
    required this.cleanExerciseMultiplier,
  });
}

class LearnTab extends StatefulWidget {
  final BrailleDevice device;
  final bool isActive;

  const LearnTab({super.key, required this.device, required this.isActive});

  @override
  State<LearnTab> createState() => _LearnTabState();
}

class _LearnTabState extends State<LearnTab> {
  static const List<String> difficultyNames = ['easy', 'medium', 'hard'];
  static const List<String> difficultyDescriptions = [
    'shows the dots for each letter, even before you enter it.',
    'pressing backspace shows you the dots for each letter.',
    'no hints. most points.',
  ];
  static const List<int> wordAmountOptions = [3, 5, 7];
  static const List<String> modeNames = ['words', 'sentence'];

  bool awaitingFinishConfirmation = false;

  static const List<_DifficultyConfig> _difficultyConfigs = [
    _DifficultyConfig(
      perLetter: 100,
      cleanWordMultiplier: 25,
      cleanExerciseMultiplier: 100,
    ),
    _DifficultyConfig(
      perLetter: 150,
      cleanWordMultiplier: 35,
      cleanExerciseMultiplier: 125,
    ),
    _DifficultyConfig(
      perLetter: 200,
      cleanWordMultiplier: 50,
      cleanExerciseMultiplier: 200,
    ),
  ];

  int difficulty = 0; // 0 = easy, 1 = medium, 2 = hard
  int wordAmount = 3; // default select for word amount
  bool sentenceMode = false; // false = random words, true = one full sentence
  bool setupConfirmed = false;
  bool exerciseFinished = false;

  int points = 0;
  double wpm = 0; // words per minute, with decimals (for example 3.2)
  int _correctLettersTyped = 0;
  DateTime? _exerciseStartTime;
  final Set<int> _awardedCleanWords = {};

  StreamSubscription<int>? pressSubscription;
  StreamSubscription<void>? backspaceSubscription;

  Set<int> pressedButtons = {};
  Set<int> correctButtons = {};

  int currentLetterIndex = 0;
  String randomisedText = "";

  Map<int, bool> answerResults = {};
  Random random = Random();

  bool get _canPlay => widget.isActive && setupConfirmed && !exerciseFinished;

  _DifficultyConfig get _currentConfig => _difficultyConfigs[difficulty];

  bool get _isSpeechEnabled {
    try {
      return SettingsScope.of(context).speechEnabled;
    } catch (_) {
      return true;
    }
  }

  // The last thing the app said, so the Replay button can repeat it.
  String _lastSpoken = "";

  void _speak(String message) {
    _lastSpoken = message;
    if (_isSpeechEnabled) {
      textToSpeech(message);
    }
  }

  /// Repeats the last spoken message. If nothing was said yet, says the
  /// current letter. Plays even with speech feedback off, because the user
  /// asked for it.
  void replaySound() {
    if (!setupConfirmed) return;

    String message = _lastSpoken;
    if (message.isEmpty && currentLetterIndex < randomisedText.length) {
      message =
          "letter ${BrailleAlphabet.spokenLetter(randomisedText[currentLetterIndex])}";
    }
    if (message.isEmpty) return;

    textToSpeech(message, force: true);
  }

  int get _finalScore {
    final effectiveWpm = wpm > 0 ? wpm : 1.0;
    return (points * effectiveWpm).round();
  }

  @override
  void initState() {
    super.initState();

    pressSubscription = widget.device.onPress.listen(submitBrailleButtons);
    // Reset on the physical device while it is READY works like Backspace.
    backspaceSubscription = widget.device.onBackspace.listen((_) {
      if (mounted) goBackOneLetter();
    });
  }

  @override
  void dispose() {
    pressSubscription?.cancel();
    backspaceSubscription?.cancel();
    super.dispose();
  }

  Future<void> startExercise() async {
    setState(() {
      setupConfirmed = true;
      exerciseFinished = false;
    });
    await loadRandomWords();
  }

  void openSetupOverlay() {
    setState(() {
      setupConfirmed = false;
      pressedButtons.clear();
      correctButtons.clear();
    });
  }

  void closeSetupOverlay() {
    setState(() {
      setupConfirmed = true;
      if (difficulty == 0 && !exerciseFinished) {
        displayCorrectButtons();
      }
    });
  }

  Future<void> loadRandomWords() async {
    exerciseFinished = false;
    awaitingFinishConfirmation = false;

    String csvData = await rootBundle.loadString(
      sentenceMode
          ? 'assets/braille_sentences.csv'
          : 'assets/braille_words_100.csv',
    );

    List<String> lines = csvData
        .split(RegExp(r'\r?\n'))
        .map(
          (line) => line
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z\s]'), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim(),
        )
        .where((line) => line.isNotEmpty)
        .toList();

    final int linesNeeded = sentenceMode ? 1 : wordAmount;

    List<String> chosenLines = [];

    for (int i = 0; i < linesNeeded; i++) {
      int randomIndex = random.nextInt(lines.length);
      chosenLines.add(lines.removeAt(randomIndex));
    }

    if (!mounted) return;

    setState(() {
      randomisedText = chosenLines.join(' ');
      currentLetterIndex = 0;
      exerciseFinished = false;
      points = 0;
      wpm = 0;
      _correctLettersTyped = 0;
      _exerciseStartTime = null;
      _awardedCleanWords.clear();
      answerResults.clear();
      pressedButtons.clear();
      correctButtons.clear();

      if (difficulty == 0) {
        displayCorrectButtons();
      }
    });

    if (setupConfirmed && randomisedText.isNotEmpty) {
      final firstLetter =
          "letter ${BrailleAlphabet.spokenLetter(randomisedText[0])}";

      if (sentenceMode) {
        // Read the whole sentence first so the user knows what they'll type.
        _speak("The sentence is: $randomisedText. First, $firstLetter");
      } else {
        _speak(firstLetter);
      }
    }
  }

  void _updateWpm() {
    final startTime = _exerciseStartTime;
    if (startTime == null) return;

    final elapsedSeconds =
        DateTime.now().difference(startTime).inMilliseconds / 1000.0;
    if (elapsedSeconds < 1) return;

    final minutes = elapsedSeconds / 60.0;
    final wordsTyped = _correctLettersTyped / 5.0;
    wpm = wordsTyped / minutes;
  }

  void _checkAndAwardCleanWords() {
    if (randomisedText.isEmpty) return;

    int start = 0;
    int wordIdx = 0;

    while (start < randomisedText.length) {
      int end = randomisedText.indexOf(' ', start);
      if (end == -1) end = randomisedText.length;

      if (end > start) {
        bool allLettersAnswered = true;
        bool allLettersCorrect = true;

        for (int i = start; i < end; i++) {
          final res = answerResults[i];
          if (res == null) {
            allLettersAnswered = false;
            break;
          }
          if (!res) {
            allLettersCorrect = false;
          }
        }

        if (allLettersAnswered &&
            allLettersCorrect &&
            !_awardedCleanWords.contains(wordIdx)) {
          _awardedCleanWords.add(wordIdx);
          final letterCount = end - start;
          points += letterCount * _currentConfig.cleanWordMultiplier;
        }
      }

      wordIdx++;
      start = end + 1;
    }
  }

  int _totalWordCount() {
    if (randomisedText.trim().isEmpty) return 0;
    return randomisedText.trim().split(RegExp(r'\s+')).length;
  }

  bool _isEntireExerciseClean() {
    for (int i = 0; i < randomisedText.length; i++) {
      if (randomisedText[i] == ' ') continue;
      if (answerResults[i] != true) return false;
    }
    return true;
  }

  Future<void> _finishExercise() async {
    setState(() {
      awaitingFinishConfirmation = false;
      exerciseFinished = true;

      _checkAndAwardCleanWords();

      if (_isEntireExerciseClean()) {
        points += _totalWordCount() * _currentConfig.cleanExerciseMultiplier;
      }
    });

    final totalLetters = randomisedText.replaceAll(' ', '').length;

    final correctAnswers = _correctLettersTyped.clamp(0, totalLetters);
    final wrongAnswers = totalLetters - correctAnswers;

    final accuracy = totalLetters == 0
        ? 0.0
        : (correctAnswers / totalLetters) * 100;

    try {
      await ScoreStorage.saveScore(
        ScoreRecord(
          score: _finalScore,
          accuracy: accuracy,
          wpm: wpm,
          difficulty: difficultyNames[difficulty],
          mode: sentenceMode ? 'Sentence' : 'Words',
          correctAnswers: correctAnswers,
          wrongAnswers: wrongAnswers,
          date: DateTime.now(),
        ),
      );
    } catch (e) {
      debugPrint('Failed to save exercise score: $e');
    }

    _speak(
      "Exercise completed! Score $_finalScore, "
      "${wpm.toStringAsFixed(1)} words per minute.",
    );
  }

  Future<void> submitBrailleButtons([int? receivedInteger]) async {
    if (!_canPlay) return;
    _exerciseStartTime ??= DateTime.now();

    if (awaitingFinishConfirmation) {
      await _finishExercise();
      return;
    }

    if (currentLetterIndex >= randomisedText.length) return;

    String nextLetter = randomisedText[currentLetterIndex];

    int nextletterIndex =
        nextLetter.toLowerCase().codeUnitAt(0) - 'a'.codeUnitAt(0);

    if (nextletterIndex < 0 || nextletterIndex >= 26) return;

    int submittedButtonBinary =
        receivedInteger ?? pressedButtons.fold<int>(0, (sum, dot) => sum + dot);

    bool isCorrect =
        submittedButtonBinary ==
        BrailleAlphabet.getCurrentLetterCode(nextletterIndex);

    if (!mounted) return;

    bool completedNow = false;

    setState(() {
      answerResults[currentLetterIndex] = isCorrect;

      if (isCorrect) {
        points += _currentConfig.perLetter;
        _correctLettersTyped++;
      }

      currentLetterIndex++;

      pressedButtons.clear();
      correctButtons.clear();

      while (currentLetterIndex < randomisedText.length &&
          randomisedText[currentLetterIndex] == ' ') {
        currentLetterIndex++;
      }

      completedNow = currentLetterIndex >= randomisedText.length;

      _updateWpm();

      if (completedNow && !isCorrect) {
        awaitingFinishConfirmation = true;
      } else if (!completedNow && difficulty == 0) {
        displayCorrectButtons();
      }
    });

    final feedback = isCorrect ? "Correct" : "Wrong";
    // After a physical submission the device waits for its dots to go down.
    final lowerDots = receivedInteger != null ? " Lower all dots." : "";

    if (completedNow && isCorrect) {
      await _finishExercise();
    } else if (completedNow) {
      _speak(
        "$feedback.$lowerDots Press Submit again to finish, "
        "or Backspace to correct the last letter.",
      );
    } else {
      _speak(
        "$feedback.$lowerDots Next, letter "
        "${BrailleAlphabet.spokenLetter(randomisedText[currentLetterIndex])}",
      );
    }

    if (receivedInteger != null) {
      await widget.device.sendBrailleResult(isCorrect);
    }
  }

  void displayCorrectButtons() {
    if (difficulty == 2) {
      correctButtons.clear();
      return;
    }

    if (currentLetterIndex >= randomisedText.length) return;

    int nextletterIndex =
        randomisedText[currentLetterIndex].toLowerCase().codeUnitAt(0) -
        'a'.codeUnitAt(0);

    if (nextletterIndex < 0 || nextletterIndex >= 26) return;

    int correctLetterCode = BrailleAlphabet.getCurrentLetterCode(
      nextletterIndex,
    );

    correctButtons.clear();

    for (int i = 0; i < 6; i++) {
      int dotBinaryValue = 1 << i;

      if ((correctLetterCode & dotBinaryValue) != 0) {
        correctButtons.add(dotBinaryValue);
      }
    }
  }

  void toggleDot(int dotBinaryValue) {
    if (!_canPlay) return;
    _exerciseStartTime ??= DateTime.now();

    setState(() {
      if (pressedButtons.contains(dotBinaryValue)) {
        pressedButtons.remove(dotBinaryValue);
      } else {
        pressedButtons.add(dotBinaryValue);
      }
    });
  }

  bool _isLetterInCleanWord(int index) {
    if (index < 0 || index >= randomisedText.length) return false;
    if (randomisedText[index] == ' ') return false;

    int start = index;
    int end = index;

    while (start > 0 && randomisedText[start - 1] != ' ') {
      start--;
    }

    while (end < randomisedText.length - 1 && randomisedText[end + 1] != ' ') {
      end++;
    }

    for (int i = start; i <= end; i++) {
      if (answerResults[i] != true) return false;
    }

    return true;
  }

  void goBackOneLetter() {
    if (!_canPlay || currentLetterIndex <= 0) return;

    int targetIndex = currentLetterIndex - 1;

    while (targetIndex > 0 && randomisedText[targetIndex] == ' ') {
      targetIndex--;
    }

    if (difficulty != 2 && _isLetterInCleanWord(targetIndex)) {
      return;
    }

    String? spokenTarget;
    String? dotsHint;

    setState(() {
      awaitingFinishConfirmation = false;
      currentLetterIndex = targetIndex;

      if (answerResults[currentLetterIndex] == true) {
        points = max(0, points - _currentConfig.perLetter);
        _correctLettersTyped = max(0, _correctLettersTyped - 1);
      }

      answerResults.remove(currentLetterIndex);

      if (difficulty == 0 || difficulty == 1) {
        displayCorrectButtons();
      } else {
        correctButtons.clear();
      }

      spokenTarget = BrailleAlphabet.spokenLetter(
        randomisedText[currentLetterIndex],
      );

      if (difficulty == 0 || difficulty == 1) {
        dotsHint = BrailleAlphabet.describeDots(
          randomisedText[currentLetterIndex].codeUnitAt(0) - 'a'.codeUnitAt(0),
        );
      }

      pressedButtons.clear();
    });

    if (spokenTarget != null) {
      _speak(
        dotsHint != null
            ? "Backspace. Letter $spokenTarget, $dotsHint"
            : "Backspace. Letter $spokenTarget",
      );
    }
  }

  Color _letterColor(ColorScheme scheme, int index) {
    final result = answerResults[index];

    if (result == null) {
      return index == currentLetterIndex
          ? scheme.onSurface
          : scheme.onSurfaceVariant;
    }

    return result ? scheme.onSurface : scheme.error;
  }

  TextDecoration _letterDecoration(int index) {
    if (index == currentLetterIndex) return TextDecoration.underline;
    if (answerResults[index] == false) return TextDecoration.lineThrough;
    return TextDecoration.none;
  }

  /// What a screen reader says for the exercise text: the whole text, where
  /// the user is, and how the answered letters went.
  String _exerciseTextSemantics() {
    if (randomisedText.isEmpty) return 'Loading exercise';

    final letters = randomisedText.replaceAll(' ', '').length;
    final answered = answerResults.length;
    final wrong = answerResults.values.where((ok) => !ok).length;
    final buffer = StringBuffer(
      sentenceMode ? 'Sentence: $randomisedText. ' : 'Words: $randomisedText. ',
    );

    if (currentLetterIndex < randomisedText.length) {
      final current = randomisedText[currentLetterIndex];
      buffer.write(
        'Current letter ${BrailleAlphabet.spokenLetter(current)}, '
        'letter ${answered + 1} of $letters. ',
      );
      if (difficulty < 2) {
        buffer.write(
          'It uses ${BrailleAlphabet.describeDots(current.codeUnitAt(0) - 'a'.codeUnitAt(0))}. ',
        );
      }
    } else if (awaitingFinishConfirmation) {
      buffer.write('All letters answered. Press Submit again to finish. ');
    }

    if (answered > 0) {
      buffer.write('${answered - wrong} correct, $wrong wrong so far.');
    }

    return buffer.toString().trim();
  }

  List<Widget> _buildConfigRows() {
    return [
      ConfigRow(
        label: 'difficulty',
        options: difficultyNames,
        selected: difficulty,
        onSelected: (i) => setState(() => difficulty = i),
      ),
      const SizedBox(height: 8),
      _buildDifficultyDescriptions(),
      const SizedBox(height: 16),
      ConfigRow(
        label: 'mode',
        options: modeNames,
        selected: sentenceMode ? 1 : 0,
        onSelected: (i) => setState(() => sentenceMode = i == 1),
      ),
      // Word count only applies to random-word mode.
      if (!sentenceMode) ...[
        const SizedBox(height: 16),
        ConfigRow(
          label: 'words',
          options: [for (final count in wordAmountOptions) '$count'],
          selected: wordAmountOptions.indexOf(wordAmount),
          onSelected: (i) => setState(() => wordAmount = wordAmountOptions[i]),
        ),
      ],
    ];
  }

  Widget _buildDifficultyDescriptions() {
    final scheme = Theme.of(context).colorScheme;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: Semantics(
        key: ValueKey(difficulty),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: difficultyDescriptions[difficulty],
              ),
            ],
          ),
          key: ValueKey(difficulty),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: scheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildResultsPopup(ColorScheme scheme) {
    final totalLetters = randomisedText.replaceAll(' ', '').length;
    final correctLetters = _correctLettersTyped.clamp(0, totalLetters);
    final accuracy = totalLetters == 0
        ? 0
        : (correctLetters / totalLetters * 100).round();

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      builder: (context, t, child) {
        final progress = t.clamp(0.0, 1.0);
        return Stack(
          children: [
            ModalBarrier(
              dismissible: false,
              color: scheme.scrim.withValues(alpha: 0.35 * progress),
            ),
            Positioned.fill(child: Opacity(opacity: progress, child: child)),
          ],
        );
      },
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: 'Exercise results',
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Material(
                color: scheme.surfaceContainerHigh,
                elevation: 6,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Finished!',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      const SizedBox(height: 20),
                      _ResultStat(
                        value: '$_finalScore',
                        label: 'points',
                        semanticsLabel: 'Final score $_finalScore points',
                        large: true,
                        liveRegion: true,
                      ),
                      const SizedBox(height: 12),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _ResultStat(
                                value: wpm.toStringAsFixed(1),
                                label: 'words per minute',
                                semanticsLabel:
                                    'Typing speed ${wpm.toStringAsFixed(1)} words per minute',
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _ResultStat(
                                value: '$accuracy%',
                                label: 'accuracy',
                                semanticsLabel: 'Accuracy $accuracy percent',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Same small primary-coloured style as the difficulty
                      // description in the setup card.
                      Text(
                        '${difficultyNames[difficulty]} · '
                        '${sentenceMode ? 'sentence' : 'words'} · '
                        '$correctLetters of $totalLetters letters correct',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: scheme.primary),
                      ),
                      const SizedBox(height: 28),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          ActionButton(
                            icon: Icons.arrow_forward,
                            label: 'Continue',
                            hint: 'Starts a new exercise with the same options',
                            primary: true,
                            onPressed: loadRandomWords,
                          ),
                          ActionButton(
                            icon: Icons.tune,
                            label: 'Settings',
                            hint:
                                'Opens the exercise setup: difficulty, mode and words',
                            onPressed: openSetupOverlay,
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
      ),
    );
  }

 
  Widget _buildGameContent(ColorScheme scheme, BoxConstraints constraints) {
    return LayoutBuilder(
      builder: (context, viewportConstraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: max(
                0.0,
                viewportConstraints.maxHeight - 48,
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DeviceStatusBanner(device: widget.device),

                  Semantics(
                    label: _exerciseTextSemantics(),
                    excludeSemantics: true,
                    child: Text.rich(
                      TextSpan(
                        children: List.generate(
                          randomisedText.length,
                          (index) {
                            return TextSpan(
                              text: randomisedText[index],
                              style: TextStyle(
                                fontFamily: monoFont,
                                fontSize: 32,
                                fontWeight: FontWeight.w500,
                                height: 1.5,
                                color: _letterColor(scheme, index),
                                decoration: _letterDecoration(index),
                                decorationColor:
                                    index == currentLetterIndex
                                        ? scheme.primary
                                        : scheme.error,
                                decorationThickness: 3,
                              ),
                            );
                          },
                        ),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),

                  const SizedBox(height: 32),

                  DotGrid(
                    pressed: pressedButtons,
                    highlighted: correctButtons,
                    onTap: toggleDot,
                  ),

                  const SizedBox(height: 32),

                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      ActionButton(
                        icon: Icons.backspace_outlined,
                        label: 'Backspace',
                        hint: 'Goes back to the previous letter',
                        onPressed: goBackOneLetter,
                      ),
                      ActionButton(
                        icon: Icons.check,
                        label: 'Submit',
                        hint: 'Checks the dots you raised against the current letter',
                        primary: true,
                        onPressed: () => submitBrailleButtons(),
                      ),
                    ],
                  ),

                  const SizedBox(height: 32),

                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      if (_isSpeechEnabled)
                        ActionButton(
                          icon: Icons.replay,
                          label: 'Replay',
                          hint: 'Says the last spoken message again',
                          onPressed: replaySound,
                        ),
                      ActionButton(
                        icon: Icons.tune,
                        label: 'Settings',
                        hint: 'Opens the exercise setup: difficulty, mode and words',
                        onPressed: openSetupOverlay,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }


  Widget _buildSetupOverlay(ColorScheme scheme) {
    return Stack(
      children: [
        ModalBarrier(
          dismissible: false,
          color: scheme.scrim.withValues(alpha: 0),
        ),
        Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: 'Exercise setup',
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Material(
                  color: scheme.surfaceContainerHigh,
                  elevation: 6,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Choose Setup',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ..._buildConfigRows(),
                        const SizedBox(height: 28),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            ActionButton(
                              icon: Icons.play_arrow,
                              label: 'Start',
                              hint: 'Starts a new exercise with these options',
                              primary: true,
                              onPressed: startExercise,
                            ),
                            ActionButton(
                              icon: Icons.close,
                              label: 'Close',
                              hint: 'Closes the setup and keeps the current exercise',
                              onPressed: closeSetupOverlay,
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
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: SizedBox.expand(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final Widget activeBody =
                _buildGameContent(scheme, constraints);

            final bool showResults =
                setupConfirmed && exerciseFinished;

            final bool blockGame =
                !setupConfirmed || exerciseFinished;

            return Stack(
              fit: StackFit.expand,
              children: [
                AbsorbPointer(
                  absorbing: blockGame,
                  child: ExcludeSemantics(
                    excluding: blockGame,
                    child: activeBody,
                  ),
                ),

                if (showResults)
                  Positioned.fill(
                    child: _buildResultsPopup(scheme),
                  ),

                if (!setupConfirmed)
                  Positioned.fill(
                    child: _buildSetupOverlay(scheme),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ResultStat extends StatelessWidget {
  final String value;
  final String label;
  final String semanticsLabel;
  final bool large;
  final bool liveRegion;

  const _ResultStat({
    required this.value,
    required this.label,
    required this.semanticsLabel,
    this.large = false,
    this.liveRegion = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      liveRegion: liveRegion,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        height: null,
        padding: EdgeInsets.symmetric(
          vertical: large ? 20 : 14,
          horizontal: 12,
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontFamily: monoFont,
                  fontSize: large ? 48 : 28,
                  fontWeight: FontWeight.bold,
                  color: large ? scheme.primary : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ),
    );
  }
}