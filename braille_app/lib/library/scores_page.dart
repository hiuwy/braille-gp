import 'dart:convert';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ScoreRecord {
  final int score;
  final double accuracy;
  final double wpm;
  final String difficulty;
  final String mode;
  final int correctAnswers;
  final int wrongAnswers;
  final DateTime date;

  ScoreRecord({
    required this.score,
    required this.accuracy,
    required this.wpm,
    required this.difficulty,
    required this.mode,
    required this.correctAnswers,
    required this.wrongAnswers,
    required this.date,
  });

  Map<String, dynamic> toJson() {
    return {
      'score': score,
      'accuracy': accuracy,
      'wpm': wpm,
      'difficulty': difficulty,
      'mode': mode,
      'correctAnswers': correctAnswers,
      'wrongAnswers': wrongAnswers,
      'date': date.toIso8601String(),
    };
  }

  factory ScoreRecord.fromJson(Map<String, dynamic> json) {
    return ScoreRecord(
      score: json['score'] as int,
      accuracy: (json['accuracy'] as num).toDouble(),
      wpm: (json['wpm'] as num).toDouble(),
      difficulty: json['difficulty'] as String,
      mode: json['mode'] as String,
      correctAnswers: json['correctAnswers'] as int,
      wrongAnswers: json['wrongAnswers'] as int,
      date: DateTime.parse(json['date'] as String),
    );
  }
}

class ScoreStorage {
  static const String _storageKey = 'braille_score_history';

  static Future<List<ScoreRecord>> getScores() async {
    final prefs = await SharedPreferences.getInstance();
    final savedScores = prefs.getString(_storageKey);

    if (savedScores == null) {
      return [];
    }

    try {
      final List<dynamic> decoded = jsonDecode(savedScores);

      final scores = decoded
          .map(
            (item) => ScoreRecord.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList();

      scores.sort((a, b) => b.date.compareTo(a.date));
      return scores;
    } catch (e) {
      debugPrint('failed to load scores: $e');
      return [];
    }
  }

  static Future<void> saveScore(ScoreRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final scores = await getScores();

    scores.add(record);

    final encoded = jsonEncode(
      scores.map((score) => score.toJson()).toList(),
    );

    await prefs.setString(_storageKey, encoded);
  }

  static Future<void> clearScores() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }
}

class ScoresPage extends StatefulWidget {
  const ScoresPage({super.key});

  @override
  State<ScoresPage> createState() => _ScoresPageState();
}

class _ScoresPageState extends State<ScoresPage> {
  late Future<List<ScoreRecord>> _scoresFuture;
  String _graphFilter = 'overall'; // overall | easy | medium | hard

  @override
  void initState() {
    super.initState();
    _loadScores();
  }

  void _loadScores() {
    _scoresFuture = ScoreStorage.getScores();
  }

  Future<void> _refreshScores() async {
    setState(() {
      _loadScores();
    });

    await _scoresFuture;
  }

  // Alphabet quiz records are saved but excluded from Learn statistics.
  bool _isLearnRecord(ScoreRecord record) {
    return record.difficulty.toLowerCase() != 'alphabet' &&
        !record.mode.toLowerCase().contains('alphabet quiz');
  }

  int _averagePoints(List<ScoreRecord> scores) {
    if (scores.isEmpty) return 0;

    final total = scores.fold<int>(
      0,
      (sum, record) => sum + record.score,
    );

    return (total / scores.length).round();
  }

  String _favoriteDifficulty(List<ScoreRecord> scores) {
    if (scores.isEmpty) return '--';

    final counts = <String, int>{
      'easy': 0,
      'medium': 0,
      'hard': 0,
    };

    for (final record in scores) {
      final difficulty = record.difficulty.toLowerCase();

      if (counts.containsKey(difficulty)) {
        counts[difficulty] = counts[difficulty]! + 1;
      }
    }

    final highestCount = counts.values.fold<int>(
      0,
      (highest, count) => count > highest ? count : highest,
    );

    if (highestCount == 0) return '--';

    final favorites = counts.entries
        .where((entry) => entry.value == highestCount)
        .map((entry) => entry.key)
        .toList();

    if (favorites.length > 1) return 'tie';

    return favorites.first;
  }

  double _averageWpm(List<ScoreRecord> scores) {
    final measuredScores = scores.where((record) => record.wpm > 0).toList();

    if (measuredScores.isEmpty) return 0;

    final total = measuredScores.fold<double>(
      0,
      (sum, record) => sum + record.wpm,
    );

    return total / measuredScores.length;
  }

  double _averageAccuracy(List<ScoreRecord> scores) {
    int totalCorrect = 0;
    int totalWrong = 0;

    for (final record in scores) {
      totalCorrect += record.correctAnswers;
      totalWrong += record.wrongAnswers;
    }

    final totalAnswers = totalCorrect + totalWrong;

    if (totalAnswers == 0) return 0;

    return (totalCorrect / totalAnswers) * 100;
  }

  ScoreRecord? _bestScore(
    List<ScoreRecord> scores,
    String difficulty,
  ) {
    final matchingScores = scores
        .where(
          (record) =>
              record.difficulty.toLowerCase() == difficulty.toLowerCase(),
        )
        .toList();

    if (matchingScores.isEmpty) return null;

    matchingScores.sort((a, b) => b.score.compareTo(a.score));

    return matchingScores.first;
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();

    return '$day/$month/$year';
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleLarge,
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
  }) { 
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.all(6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: scheme.primary, size: 28),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 4),
            Text(title, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _buildLearnProgress(List<ScoreRecord> scores) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('learn progress'),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                title: 'average points',
                value: _averagePoints(scores).toStringAsFixed(0),
                icon: Icons.star,
              ),
            ),
            Expanded(
              child: _buildStatCard(
                title: 'favorite difficulty',
                value: _favoriteDifficulty(scores),
                icon: Icons.school,
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                title: 'average words per minute',
                value: _averageWpm(scores).toStringAsFixed(1),
                icon: Icons.speed,
              ),
            ),
            Expanded(
              child: _buildStatCard(
                title: 'average accuracy',
                value: '${_averageAccuracy(scores).toStringAsFixed(1)}%',
                icon: Icons.track_changes,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatistics(List<ScoreRecord> scores) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('statistics'),
        _buildPointsGraph(scores),
      ],
    );
  }

  Widget _buildPointsGraph(List<ScoreRecord> scores) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    // Filter by the selected difficulty, oldest first.
    final activityScores = scores
        .where(_isLearnRecord)
        .where(
          (record) =>
              _graphFilter == 'overall' ||
              record.difficulty.toLowerCase() == _graphFilter,
        )
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    final filterChips = SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          textStyle: theme.textTheme.labelMedium,
          // Lighter outline around and between the segments.
          side: BorderSide(color: scheme.outlineVariant),
        ),
        segments: const [
          ButtonSegment(value: 'overall', label: Text('overall')),
          ButtonSegment(value: 'easy', label: Text('easy')),
          ButtonSegment(value: 'medium', label: Text('medium')),
          ButtonSegment(value: 'hard', label: Text('hard')),
        ],
        selected: {_graphFilter},
        onSelectionChanged: (selection) =>
            setState(() => _graphFilter = selection.first),
      ),
    );

    Widget cardBody;

    if (activityScores.isEmpty) {
      cardBody = Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Text(
            _graphFilter == 'overall'
                ? 'no activities completed yet'
                : 'no $_graphFilter activities completed yet',
            style: labelStyle,
          ),
        ),
      );
    } else {
      final count = activityScores.length;
      final maxScore = activityScores.fold<int>(
        0,
        (highest, r) => r.score > highest ? r.score : highest,
      );

      // Extra headroom so the labels above the points don't get clipped.
      final yInterval = ((maxScore <= 0 ? 4 : maxScore * 1.2) / 4)
          .ceil()
          .clamp(1, 1 << 30)
          .toDouble();
      final maxY = yInterval * 4;

      final xInterval = count > 6 ? (count / 5).ceilToDouble() : 1.0;

      // With lots of points, only label every nth one (and always the last).
      final labelStep = count > 12 ? (count / 10).ceil() : 1;
      bool showLabel(int index) =>
          index % labelStep == 0 || index == count - 1;

      final spots = [
        for (var i = 0; i < count; i++)
          FlSpot(i + 1.0, activityScores[i].score.toDouble()),
      ];

      final lineBar = LineChartBarData(
        spots: spots,
        isCurved: true,
        curveSmoothness: 0.25,
        preventCurveOverShooting: true,
        barWidth: 3.5,
        isStrokeCapRound: true,
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.tertiary],
        ),
        dotData: FlDotData(
          show: count <= 20,
          getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
            radius: 4,
            color: scheme.surface,
            strokeWidth: 2.5,
            strokeColor: scheme.primary,
          ),
        ),
        belowBarData: BarAreaData(
          show: true,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              scheme.primary.withOpacity(0.25),
              scheme.primary.withOpacity(0.0),
            ],
          ),
        ),
      );

      cardBody = MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: SizedBox(
          height: 260,
          child: LineChart(
            key: ValueKey(_graphFilter), // fresh chart when the filter changes
            LineChartData(
              minX: 1,
              maxX: count > 1 ? count.toDouble() : 2,
              minY: 0,
              maxY: maxY,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: yInterval,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: scheme.outlineVariant.withOpacity(0.3),
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    interval: xInterval,
                    getTitlesWidget: (value, meta) {
                      if (value != value.roundToDouble()) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text('${value.toInt()}', style: labelStyle),
                      );
                    },
                  ),
                ),
              ),
              lineBarsData: [lineBar],

              showingTooltipIndicators: [
                for (var i = 0; i < count; i++)
                  if (showLabel(i))
                    ShowingTooltipIndicators([
                      LineBarSpot(lineBar, 0, spots[i]),
                    ]),
              ],
              lineTouchData: LineTouchData(
                handleBuiltInTouches: false, // keeps the labels pinned in place
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => Colors.transparent,
                  tooltipPadding: EdgeInsets.zero,
                  tooltipMargin: 10,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                    return LineTooltipItem(
                      '${spot.y.toInt()}',
                      TextStyle(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            duration: const Duration(milliseconds: 400),
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.all(6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('points per activity', style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            filterChips,
            const SizedBox(height: 24),
            cardBody,
          ],
        ),
      ),
    );
  }

  Widget _buildBestScores(List<ScoreRecord> scores) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('best scores'),
        _buildBestScoreTile('easy', _bestScore(scores, 'easy')),
        _buildBestScoreTile('medium', _bestScore(scores, 'medium')),
        _buildBestScoreTile('hard', _bestScore(scores, 'hard')),
      ],
    );
  }

  Widget _buildBestScoreTile(String difficulty, ScoreRecord? record) {
    final theme = Theme.of(context);

    return Card(
      child: ListTile(
        leading: Icon(
          Icons.emoji_events,
          color: theme.colorScheme.primary,
        ),
        title: Text(difficulty),
        subtitle: record == null
            ? const Text('no scores yet')
            : Text(
                '${record.accuracy.toStringAsFixed(1)}% accuracy',
              ),
        trailing: Text(
          record == null ? '--' : '${record.score} pts',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildRecentScores(List<ScoreRecord> scores) {
    final recentScores = scores.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('recent scores'),
        if (recentScores.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('no exercises completed yet'),
            ),
          )
        else
          ...recentScores.map(
            (record) => _ScoreTile(
              record: record,
              formattedDate: _formatDate(record.date),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('scores & progress'),
      ),
      body: FutureBuilder<List<ScoreRecord>>(
        future: _scoresFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Text('failed to load scores: ${snapshot.error}'),
            );
          }

          final allScores = snapshot.data ?? [];

          // Keep alphabet quiz records stored, but exclude them from
          // statistics, best scores, and recent Learn exercises.
          final learnScores = allScores
              .where(_isLearnRecord)
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date));

          return RefreshIndicator(
            onRefresh: _refreshScores,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildStatistics(learnScores),
                _buildLearnProgress(learnScores),
                _buildBestScores(learnScores),
                _buildRecentScores(learnScores),
                const SizedBox(height: 20),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ScoreTile extends StatelessWidget {
  final ScoreRecord record;
  final String formattedDate;

  const _ScoreTile({
    required this.record,
    required this.formattedDate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${record.difficulty} · ${record.mode.toLowerCase()}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${record.score} pts',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'accuracy: ${record.accuracy.toStringAsFixed(1)}%',
            ),
            if (record.wpm > 0)
              Text(
                'speed: ${record.wpm.toStringAsFixed(1)} wpm',
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}