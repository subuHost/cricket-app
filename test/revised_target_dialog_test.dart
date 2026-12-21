import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';
import 'package:cricket_app/features/matches/presentation/revised_target_dialog.dart';

void main() {
  final match = CricketMatch(
    id: 'm',
    code: '1',
    ownerId: 'o',
    teamA: const TeamRef(id: 'A', name: 'Alpha', shortName: 'ALP'),
    teamB: const TeamRef(id: 'B', name: 'Bravo', shortName: 'BRA'),
    overs: 10,
    battingFirstTeamId: 'A',
  );
  // Alpha make 60 in 10 overs.
  final balls = [
    for (var i = 0; i < 60; i++)
      Ball(
        seq: i + 1,
        innings: 0,
        strikerId: 'a1',
        nonStrikerId: 'a2',
        bowlerId: 'b1',
        batRuns: 1,
      ),
  ];
  final state = MatchScoring.stateFor(match, balls);

  /// Opens the dialog. The inner future completes with what it returns.
  Future<(Future<RevisedTargetChoice?>,)> open(WidgetTester tester) async {
    late Future<RevisedTargetChoice?> result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => result = showDialog<RevisedTargetChoice>(
              context: context,
              builder: (_) => RevisedTargetDialog(match: match, state: state),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return (result,);
  }

  testWidgets('cutting overs suggests a lower target and saves it', (
    tester,
  ) async {
    final (pending,) = await open(tester);
    expect(find.text('61'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '10'), '5');
    await tester.pump();
    final expected = MatchScoring.parTarget(match, state, 5);
    expect(expected, lessThan(61));
    expect(find.text('$expected'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final result = await pending;
    expect(result!.overs, 5);
    expect(result.target, expected);
  });

  testWidgets('more overs than the match is not allowed', (tester) async {
    await open(tester);
    await tester.enterText(find.widgetWithText(TextField, '10'), '12');
    await tester.pump();
    expect(find.text('Between 1 and 10'), findsOneWidget);
  });
}
