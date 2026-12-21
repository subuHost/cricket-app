import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';
import 'package:cricket_app/features/matches/presentation/scorecard_view.dart';

void main() {
  CricketMatch liveMatch() {
    final m = CricketMatch(
      id: 'm',
      code: '1',
      ownerId: 'o',
      teamA: const TeamRef(id: 'A', name: 'Alpha', shortName: 'ALP'),
      teamB: const TeamRef(id: 'B', name: 'Bravo', shortName: 'BRA'),
      overs: 5,
      battingFirstTeamId: 'A',
      status: MatchStatus.live,
      playerNames: const {'a1': 'Rohit', 'a2': 'Virat', 'b1': 'Bumrah'},
    );
    final balls = [
      for (var i = 0; i < 4; i++)
        Ball(
          seq: i + 1,
          innings: 0,
          strikerId: 'a1',
          nonStrikerId: 'a2',
          bowlerId: 'b1',
          batRuns: i == 3 ? 6 : 0,
        ),
    ];
    final snapshot = MatchScoring.snapshotFor(
      m,
      MatchScoring.stateFor(m, balls),
    );
    m.live = snapshot.buildLive();
    m.scorecard = snapshot.buildScorecard();
    return m;
  }

  Future<void> pump(WidgetTester tester, CricketMatch m) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: ScorecardView(match: m)),
      ),
    ),
  );

  testWidgets('live card shows the newest commentary lines', (tester) async {
    appLanguage.value = 'en';
    await pump(tester, liveMatch());
    expect(find.textContaining('Bumrah to Rohit, SIX!'), findsOneWidget);
    expect(find.text('0.2'), findsOneWidget);
    // Only the 3 newest lines are shown on the scorecard.
    expect(find.text('0.1'), findsNothing);
  });

  testWidgets('commentary follows the app language', (tester) async {
    appLanguage.value = 'hi';
    addTearDown(() => appLanguage.value = 'en');
    await pump(tester, liveMatch());
    expect(find.textContaining('छक्का!'), findsOneWidget);
  });
}
