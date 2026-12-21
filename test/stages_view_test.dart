import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/tournaments/presentation/stages_view.dart';

TeamRef team(String id) => TeamRef(id: id, name: 'Team $id', shortName: id);

CricketMatch scheduled(String a, String b, {int? koRound, int? koSlot}) =>
    CricketMatch(
      id: '$a$b',
      code: '1',
      ownerId: 'o',
      teamA: team(a),
      teamB: team(b),
      stage: koRound == null ? null : CricketMatch.knockoutStage,
      koRound: koRound,
      koSlot: koSlot,
    );

void main() {
  testWidgets('setup dialog returns groups and qualifiers', (tester) async {
    StageSetup? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showDialog<StageSetup>(
              context: context,
              builder: (_) => const StageSetupDialog(teamCount: 8),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // 8 teams start as 2 groups of 4 (12 matches), top 2 from each.
    expect(find.textContaining('12 matches'), findsOneWidget);
    expect(find.textContaining('4 teams in the knockouts'), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(result?.groups, 2);
    expect(result?.qualifiers, 2);
  });

  testWidgets('bracket shows byes, matches and later rounds', (tester) async {
    final t = Tournament(
      id: 't',
      name: 'Cup',
      ownerId: 'o',
      teamIds: ['1', '2', '3'],
      qualifiersPerGroup: 3,
      knockoutSeeds: ['1', '2', '3'],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KnockoutView(
            tournament: t,
            matches: [
              scheduled('1', '2'),
              scheduled('2', '3', koRound: 1, koSlot: 1),
            ],
            isOwner: false,
          ),
        ),
      ),
    );
    expect(find.text('Semi-final'), findsOneWidget);
    expect(find.text('Final'), findsOneWidget);
    expect(find.text('Goes through with a bye'), findsOneWidget);
    expect(find.text('Team 2 vs Team 3'), findsOneWidget);
    expect(find.text('Team 1 vs To be decided'), findsOneWidget);
  });

  testWidgets('group tables are drawn for each group', (tester) async {
    final t = Tournament(
      id: 't',
      name: 'Cup',
      ownerId: 'o',
      teamIds: ['a', 'b', 'c', 'd'],
      groups: const [
        Group('A', ['a', 'b']),
        Group('B', ['c', 'd']),
      ],
      qualifiersPerGroup: 1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupStandingsView(
            tournament: t,
            matches: [scheduled('a', 'b'), scheduled('c', 'd')],
          ),
        ),
      ),
    );
    expect(find.text('Group A'), findsOneWidget);
    expect(find.text('Group B'), findsOneWidget);
    expect(find.text('1. Team a'), findsOneWidget);
  });
}
