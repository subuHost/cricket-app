import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';
import 'package:cricket_app/features/matches/presentation/scorecard_view.dart';
import 'package:cricket_app/features/matches/presentation/wagon_wheel.dart';

void main() {
  CricketMatch played() {
    final match = CricketMatch(
      id: 'm',
      code: '1',
      ownerId: 'o',
      teamA: const TeamRef(id: 'A', name: 'Alpha', shortName: 'ALP'),
      teamB: const TeamRef(id: 'B', name: 'Bravo', shortName: 'BRA'),
      overs: 2,
      battingFirstTeamId: 'A',
    )..status = MatchStatus.live;
    var seq = 0;
    Ball ball(
      String s,
      String n, {
      int runs = 0,
      int? zone,
      Wicket? wicket,
      int innings = 0,
    }) => Ball(
      seq: ++seq,
      innings: innings,
      strikerId: s,
      nonStrikerId: n,
      bowlerId: innings == 0 ? 'b1' : 'a1',
      batRuns: runs,
      shotZone: zone,
      wicket: wicket,
    );
    final balls = [
      ball('a1', 'a2', runs: 4, zone: 2),
      ball('a1', 'a2', runs: 1, zone: 7),
      ball('a2', 'a1', runs: 6, zone: 8),
      ball(
        'a2',
        'a1',
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a2'),
      ),
      ball('a3', 'a1', runs: 2, zone: 5),
      ball('a3', 'a1'),
      ball('a1', 'a3', runs: 1),
      ball('b1', 'b2', runs: 4, zone: 1, innings: 1),
    ];
    final state = MatchScoring.stateFor(match, balls, inningsStarted: 2);
    final snap = MatchScoring.snapshotFor(match, state);
    match
      ..live = snap.buildLive()
      ..scorecard = snap.buildScorecard();
    return match;
  }

  testWidgets('scorecard shows partnerships and all three charts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ScorecardView(match: played())),
        ),
      ),
    );
    expect(find.text('Partnerships'), findsWidgets);
    expect(find.text('Partnership: 4 (1)'), findsOneWidget);
    expect(find.text('Manhattan'), findsOneWidget);

    await tester.tap(find.text('Worm'));
    await tester.pump();
    expect(find.textContaining('Team total after each over'), findsOneWidget);

    await tester.tap(find.text('Wagon wheel'));
    await tester.pump();
    expect(find.byType(WagonWheel), findsOneWidget);
    expect(find.text('All batters'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping the field picks a zone; skip returns none', (
    tester,
  ) async {
    int? picked = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                picked = await showShotZonePicker(context, runs: 4),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(WagonWheel));
    // Up and a little right of the middle: long off (zone 1).
    await tester.tapAt(
      field.center + Offset(field.width * 0.1, -field.height * 0.35),
    );
    await tester.pumpAndSettle();
    expect(picked, 1);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // Right of the batter, a bit behind square: point (zone 3).
    await tester.tapAt(
      field.center + Offset(field.width * 0.4, field.height * 0.15),
    );
    await tester.pumpAndSettle();
    expect(picked, 3);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(picked, isNull);
  });
}
