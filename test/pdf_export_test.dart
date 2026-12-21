import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/export/data/pdf_text.dart';
import 'package:cricket_app/features/export/data/scorecard_pdf.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';
import 'package:cricket_app/features/tournaments/domain/tournament_standings.dart';

/// Records which text was drawn as a picture and returns a 1x1 PNG.
class FakeRasterizer implements TextRasterizer {
  final drawn = <String>[];

  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  @override
  Future<RasterText> rasterize(
    String text,
    double size,
    bool bold,
    PdfColor color,
  ) async {
    drawn.add(text);
    return RasterText(_png, text.length * size / 2, size * 1.2);
  }
}

/// A finished one-over match scored through the real engine, so the PDF is
/// built from the same scorecard map the app saves.
CricketMatch playedMatch({
  String id = 'm1',
  String teamA = 'Pune Lions',
  String teamB = 'Nashik XI',
  String batterName = 'Ravi',
  int runsPerBallA = 2,
}) {
  final m = CricketMatch(
    id: id,
    code: '1234',
    ownerId: 'o',
    teamA: TeamRef(id: '${id}A', name: teamA, shortName: 'A'),
    teamB: TeamRef(id: '${id}B', name: teamB, shortName: 'B'),
    tournamentId: 't1',
    round: 1,
    overs: 1,
    playersPerSide: 3,
    ground: 'Deccan Gymkhana',
    status: MatchStatus.completed,
    tossWinnerId: '${id}A',
    tossDecision: 'bat',
    battingFirstTeamId: '${id}A',
    xiA: ['a1', 'a2', 'a3'],
    xiB: ['b1', 'b2', 'b3'],
    playerNames: {
      'a1': batterName,
      'a2': 'Amit',
      'a3': 'Sagar',
      'b1': 'Kiran',
      'b2': 'Vijay',
      'b3': 'Om',
    },
    inningsStarted: 2,
  );
  var seq = 0;
  final balls = [
    for (var i = 0; i < 6; i++)
      Ball(
        seq: ++seq,
        innings: 0,
        strikerId: 'a1',
        nonStrikerId: 'a2',
        bowlerId: 'b3',
        batRuns: runsPerBallA,
      ),
    for (var i = 0; i < 6; i++)
      Ball(
        seq: ++seq,
        innings: 1,
        strikerId: 'b1',
        nonStrikerId: 'b2',
        bowlerId: 'a3',
        batRuns: 1,
      ),
  ];
  final state = MatchScoring.stateFor(m, balls);
  final snap = MatchScoring.snapshotFor(m, state);
  final winner = runsPerBallA > 1 ? m.teamA.id : m.teamB.id;
  return m
    ..scorecard = snap.buildScorecard()
    ..resultText = '${m.team(winner).name} won'
    ..winnerTeamId = winner
    ..inningsSummaries = snap.buildInningsSummaries()
    ..playerMatchStats = {
      'a1': {
        'name': batterName,
        'runs': 6 * runsPerBallA,
        'balls': 6,
        'wickets': 0,
        'runsConceded': 0,
        'points': 20,
      },
      'a3': {
        'name': 'Sagar',
        'runs': 0,
        'balls': 0,
        'wickets': 0,
        'runsConceded': 6,
        'points': 3,
      },
    }
    ..awards = {
      'playerOfMatch': {'id': 'a1', 'name': batterName, 'points': 20},
    };
}

bool isPdf(Uint8List bytes) => ascii.decode(bytes.sublist(0, 5)) == '%PDF-';

void main() {
  tearDown(() => appLanguage.value = 'en');

  group('scorecard PDF', () {
    test('builds a PDF with no pictures for English text', () async {
      final fake = FakeRasterizer();
      final bytes = await buildScorecardPdf(playedMatch(), rasterizer: fake);
      expect(isPdf(bytes), isTrue);
      expect(fake.drawn, isEmpty);
    });

    test('draws Hindi names as pictures, once each', () async {
      final fake = FakeRasterizer();
      final m = playedMatch(teamA: 'पुणे लायंस', batterName: 'रवि');
      final bytes = await buildScorecardPdf(m, rasterizer: fake);
      expect(isPdf(bytes), isTrue);
      expect(fake.drawn, contains('पुणे लायंस'));
      expect(fake.drawn, contains('रवि'));
      expect(fake.drawn.toSet().length, fake.drawn.length);
      expect(fake.drawn.every((s) => !PdfText.isPlain(s)), isTrue);
    });

    test('Hindi labels are drawn as pictures in Hindi mode', () async {
      appLanguage.value = 'hi';
      final fake = FakeRasterizer();
      await buildScorecardPdf(playedMatch(), rasterizer: fake);
      expect(fake.drawn, contains(tr('Batting')));
      expect(fake.drawn, isNot(contains('Ravi')));
    });

    test('a match with no balls still makes a PDF', () async {
      final m = CricketMatch(
        id: 'x',
        code: '1',
        ownerId: 'o',
        teamA: const TeamRef(id: 'A', name: 'A', shortName: 'A'),
        teamB: const TeamRef(id: 'B', name: 'B', shortName: 'B'),
      );
      expect(isPdf(await buildScorecardPdf(m)), isTrue);
    });
  });

  group('tournament PDF', () {
    final tournament = Tournament(
      id: 't1',
      name: 'Pune Premier League',
      city: 'Pune',
      ownerId: 'o',
      teamIds: ['m1A', 'm1B'],
      sponsorName: 'Shree Sports',
    );

    test('builds a PDF with table, results and leaders', () async {
      final fake = FakeRasterizer();
      final bytes = await buildTournamentPdf(tournament, [
        playedMatch(),
      ], rasterizer: fake);
      expect(isPdf(bytes), isTrue);
      expect(fake.drawn, isEmpty);
    });

    test('builds a PDF before any match is played', () async {
      expect(isPdf(await buildTournamentPdf(tournament, const [])), isTrue);
    });
  });

  group('TournamentStandings', () {
    test('points table and leaders from completed matches', () {
      final s = TournamentStandings.of(
        ['m1A', 'm1B'],
        [
          playedMatch(),
          CricketMatch(
            id: 'm2',
            code: '2',
            ownerId: 'o',
            teamA: const TeamRef(id: 'm1A', name: 'Pune Lions', shortName: ''),
            teamB: const TeamRef(id: 'm1B', name: 'Nashik XI', shortName: ''),
            status: MatchStatus.abandoned,
          ),
        ],
      );
      final top = s.table.first;
      expect(s.teamName(top.teamId), 'Pune Lions');
      expect(top.played, 2);
      expect(top.won, 1);
      expect(top.noResult, 1);
      expect(top.points, 3);
      expect(formatNrr(top.netRunRate), '+6.000');
      expect(s.byPoints.first.name, 'Ravi');
      expect(s.byPoints.first.playerOfMatch, 1);
      expect(s.byRuns.single.runs, 12);
      expect(s.byWickets, isEmpty);
    });
  });

  test('pdfFileName keeps letters, digits and hyphens', () {
    expect(
      pdfFileName('Pune Lions vs Nashik XI'),
      'Pune-Lions-vs-Nashik-XI.pdf',
    );
    expect(pdfFileName('पुणे vs नाशिक'), 'vs.pdf');
    expect(pdfFileName('रवि'), 'scorecard.pdf');
  });
}
