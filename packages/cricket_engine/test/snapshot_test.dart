import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

void main() {
  test('every XI player gets a stats row, even without batting or bowling', () {
    const cfg = MatchConfig(
      teamAId: 'A',
      teamBId: 'B',
      battingFirstTeamId: 'A',
      overs: 1,
      playersPerSide: 3,
    );
    final state = ScoringEngine.replay(cfg, [
      const Ball(
        seq: 1,
        innings: 0,
        strikerId: 'a1',
        nonStrikerId: 'a2',
        bowlerId: 'b1',
        batRuns: 4,
      ),
    ]);
    final stats = MatchSnapshot(
      state: state,
      names: const {},
      teamNames: const {},
      teamShortNames: const {},
      squads: const {
        'A': ['a1', 'a2', 'a3'],
        'B': ['b1', 'b2', 'b3'],
      },
    ).buildPlayerStats();
    expect(stats.keys, containsAll(['a1', 'a2', 'a3', 'b1', 'b2', 'b3']));
    expect(stats['a3']!['batted'], isFalse);
    expect(stats['b3']!['teamId'], 'B');
    expect(stats['a1']!['runs'], 4);
  });
}
