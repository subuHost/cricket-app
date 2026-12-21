import 'package:flutter_test/flutter_test.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/tournaments/domain/tournament_stages.dart';

TeamRef team(String id) => TeamRef(id: id, name: 'Team $id', shortName: id);

/// A finished 10-over match that [winner] won by 10 runs.
CricketMatch won(
  String a,
  String b,
  String winner, {
  String? group,
  int? koRound,
  int? koSlot,
}) {
  final loser = winner == a ? b : a;
  return CricketMatch(
    id: '$a$b',
    code: '1',
    ownerId: 'o',
    teamA: team(a),
    teamB: team(b),
    group: group,
    stage: koRound == null ? null : CricketMatch.knockoutStage,
    koRound: koRound,
    koSlot: koSlot,
    status: MatchStatus.completed,
    winnerTeamId: winner,
    inningsSummaries: [
      InningsSummary(
        teamId: winner,
        runs: 100,
        wickets: 5,
        legalBalls: 60,
        allOut: false,
      ),
      InningsSummary(
        teamId: loser,
        runs: 90,
        wickets: 5,
        legalBalls: 60,
        allOut: false,
      ),
    ],
  );
}

void main() {
  final tournament = Tournament(
    id: 't',
    name: 'Cup',
    ownerId: 'o',
    teamIds: ['a1', 'a2', 'a3', 'b1', 'b2', 'b3'],
    groups: const [
      Group('A', ['a1', 'a2', 'a3']),
      Group('B', ['b1', 'b2', 'b3']),
    ],
    qualifiersPerGroup: 2,
  );
  final groupMatches = [
    won('a1', 'a2', 'a1', group: 'A'),
    won('a1', 'a3', 'a1', group: 'A'),
    won('a2', 'a3', 'a2', group: 'A'),
    won('b1', 'b2', 'b1', group: 'B'),
    won('b1', 'b3', 'b1', group: 'B'),
    won('b2', 'b3', 'b2', group: 'B'),
  ];

  test('each group has its own table', () {
    final standings = TournamentStages(tournament, groupMatches).standings();
    expect(standings.map((s) => s.$1.name), ['A', 'B']);
    expect(standings[0].$2.map((r) => r.teamId), ['a1', 'a2', 'a3']);
    expect(standings[0].$2.first.played, 2);
    expect(standings[1].$2.map((r) => r.teamId), ['b1', 'b2', 'b3']);
  });

  test('knockout matches stay out of the points table', () {
    final stages = TournamentStages(tournament, [
      ...groupMatches,
      won('a1', 'b2', 'b2', koRound: 1, koSlot: 0),
    ]);
    expect(stages.standings()[0].$2.first.played, 2);
    expect(stages.knockoutMatches.length, 1);
  });

  test('seeds cross over and the bracket fills from results', () {
    final stages = TournamentStages(tournament, groupMatches);
    expect(stages.unfinishedGroupMatches, 0);
    final seeds = stages.seedsFromTables(2);
    expect(seeds, ['a1', 'b1', 'a2', 'b2']);

    final started = Tournament(
      id: 't',
      name: 'Cup',
      ownerId: 'o',
      groups: tournament.groups,
      qualifiersPerGroup: 2,
      knockoutSeeds: seeds,
    );
    var ko = TournamentStages(started, groupMatches);
    expect(ko.tiesToCreate().map((t) => '${t.teamAId}v${t.teamBId}'), [
      'a1vb2',
      'b1va2',
    ]);

    ko = TournamentStages(started, [
      ...groupMatches,
      won('a1', 'b2', 'b2', koRound: 1, koSlot: 0),
      won('b1', 'a2', 'b1', koRound: 1, koSlot: 1),
    ]);
    final finalTie = ko.tiesToCreate().single;
    expect(
      [finalTie.round, finalTie.teamAId, finalTie.teamBId],
      [2, 'b1', 'b2'],
    );
    expect(ko.champion, isNull);

    ko = TournamentStages(started, [
      ...ko.groupMatches,
      ...ko.knockoutMatches,
      won('b1', 'b2', 'b2', koRound: 2, koSlot: 0),
    ]);
    expect(ko.tiesToCreate(), isEmpty);
    expect(ko.champion, 'b2');
  });

  test('old tournaments without groups are one league', () {
    final old = Tournament(
      id: 't',
      name: 'Old',
      ownerId: 'o',
      teamIds: ['x', 'y'],
    );
    final standings = TournamentStages(old, [won('x', 'y', 'y')]).standings();
    expect(standings.single.$1.name, '');
    expect(standings.single.$2.first.teamId, 'y');
    expect(old.hasKnockouts, isFalse);
  });
}
