import 'package:flutter/foundation.dart';

/// A very small in-memory score used only by the step 1 streaming test.
///
/// The real scoring engine (step 3) will replace this. It exists so we can
/// tap buttons and check that the score bar on the YouTube stream updates.
class TestScore extends ChangeNotifier {
  String battingTeam = 'Tigers';
  String bowlingTeam = 'Lions';
  int runs = 0;
  int wickets = 0;
  int legalBalls = 0;
  final List<String> recentBalls = [];

  String get overs => '${legalBalls ~/ 6}.${legalBalls % 6}';

  void addRuns(int value) {
    runs += value;
    legalBalls++;
    _push(value == 0 ? '•' : '$value');
  }

  void addWicket() {
    wickets++;
    legalBalls++;
    _push('W');
  }

  void addWide() {
    runs++;
    _push('Wd');
  }

  void reset() {
    runs = 0;
    wickets = 0;
    legalBalls = 0;
    recentBalls.clear();
    notifyListeners();
  }

  void _push(String ball) {
    recentBalls.add(ball);
    if (recentBalls.length > 6) recentBalls.removeAt(0);
    notifyListeners();
  }
}
