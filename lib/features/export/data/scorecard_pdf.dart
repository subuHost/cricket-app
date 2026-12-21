import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:cricket_app/app/config.dart';
import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/export/data/pdf_text.dart';
import 'package:cricket_app/features/tournaments/domain/tournament_standings.dart';

// PDF files for a match scorecard and a tournament summary. Both are built
// from data the screens already have (the match's `scorecard` snapshot and
// the tournament's match list), so making a PDF costs no extra reads.

const _accent = PdfColor.fromInt(0xFF15803D);
const _grey = PdfColor.fromInt(0xFF6B7280);
const _line = PdfColor.fromInt(0xFFD1D5DB);
const _shade = PdfColor.fromInt(0xFFF3F4F6);

/// The full scorecard of one match as an A4 PDF.
Future<Uint8List> buildScorecardPdf(
  CricketMatch m, {
  TextRasterizer? rasterizer,
}) {
  return PdfText.render(
    title: m.title,
    rasterizer: rasterizer,
    (doc, t) => doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (ctx) => _footer(
          t,
          ctx,
          '${tr('Live scorecard')}: ${AppConfig.scorecardUrl(m.id)}',
        ),
        build: (ctx) => [
          ..._matchHeader(t, m),
          for (final raw in (m.scorecard['innings'] as List?) ?? const [])
            ..._innings(t, Map<String, dynamic>.from(raw as Map)),
          if (m.sponsorName.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            t(
              '${tr('Sponsor')}: ${m.sponsorName}'
              '${m.sponsorText.isEmpty ? '' : ' - ${m.sponsorText}'}',
              color: _grey,
            ),
          ],
        ],
      ),
    ),
  );
}

/// Points table, results and top players of a tournament as an A4 PDF.
Future<Uint8List> buildTournamentPdf(
  Tournament tournament,
  List<CricketMatch> matches, {
  TextRasterizer? rasterizer,
}) {
  final s = TournamentStandings.of(tournament.teamIds, matches);
  return PdfText.render(
    title: tournament.name,
    rasterizer: rasterizer,
    (doc, t) => doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (ctx) => _footer(
          t,
          ctx,
          '${tr('Tournament page')}: ${AppConfig.tournamentUrl(tournament.id)}',
        ),
        build: (ctx) => [
          t(tournament.name, size: 18, bold: true),
          pw.SizedBox(height: 2),
          t(
            [
              if (tournament.city.isNotEmpty) tournament.city,
              '${tournament.teamIds.length} ${tr('Teams')}',
              '${tournament.overs} ${tr('Overs')}',
              if (tournament.startDate != null) _date(tournament.startDate!),
            ].join(' · '),
            color: _grey,
          ),
          if (tournament.sponsorName.isNotEmpty)
            t(
              '${tr('Sponsor')}: ${tournament.sponsorName}'
              '${tournament.sponsorText.isEmpty ? '' : ' - ${tournament.sponsorText}'}',
              color: _grey,
            ),
          if (s.byPoints.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            t(
              '${tr('Player of the tournament')}: ${s.byPoints.first.name} '
              '(${s.byPoints.first.points} MVP pts)',
              bold: true,
            ),
          ],
          _heading(t, tr('Points table')),
          _table(
            t,
            widths: const [5, 1, 1, 1, 1.2, 1.2, 1.8],
            header: ['Team', 'P', 'W', 'L', 'T/NR', 'Pts', 'NRR'],
            rows: [
              for (final r in s.table)
                [
                  s.teamName(r.teamId),
                  '${r.played}',
                  '${r.won}',
                  '${r.lost}',
                  '${r.tied + r.noResult}',
                  '${r.points}',
                  formatNrr(r.netRunRate),
                ],
            ],
            boldColumn: 5,
          ),
          _heading(t, tr('Results')),
          if (matches.isEmpty) t(tr('No matches yet'), color: _grey),
          for (final m in matches) _resultRow(t, m),
          if (s.byPoints.isNotEmpty) ...[
            _heading(t, tr('MVP points')),
            _table(
              t,
              widths: const [0.6, 5, 2, 1.6],
              header: ['#', tr('Player'), tr('Player of the match'), 'Pts'],
              rows: [
                for (final (i, p) in s.byPoints.take(10).indexed)
                  [
                    '${i + 1}',
                    p.name,
                    p.playerOfMatch > 0 ? '${p.playerOfMatch}' : '',
                    '${p.points}',
                  ],
              ],
              boldColumn: 3,
              leftColumns: 2,
            ),
          ],
          if (s.byRuns.isNotEmpty) ...[
            _heading(t, tr('Most runs')),
            _table(
              t,
              widths: const [0.6, 5, 1.4, 1.4, 1.4],
              header: ['#', tr('Player'), 'R', 'B', 'SR'],
              rows: [
                for (final (i, p) in s.byRuns.take(10).indexed)
                  [
                    '${i + 1}',
                    p.name,
                    '${p.runs}',
                    '${p.balls}',
                    p.balls == 0
                        ? '-'
                        : (p.runs * 100 / p.balls).toStringAsFixed(1),
                  ],
              ],
              boldColumn: 2,
              leftColumns: 2,
            ),
          ],
          if (s.byWickets.isNotEmpty) ...[
            _heading(t, tr('Most wickets')),
            _table(
              t,
              widths: const [0.6, 5, 1.4, 1.4],
              header: ['#', tr('Player'), 'W', 'R'],
              rows: [
                for (final (i, p) in s.byWickets.take(10).indexed)
                  ['${i + 1}', p.name, '${p.wickets}', '${p.runsConceded}'],
              ],
              boldColumn: 2,
              leftColumns: 2,
            ),
          ],
        ],
      ),
    ),
  );
}

/// A file name like `Pune-Lions-vs-Nashik-XI.pdf` (letters, digits and
/// hyphens only, so every phone and app accepts it).
String pdfFileName(String title) {
  final slug = title
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final short = slug.length > 60 ? slug.substring(0, 60) : slug;
  return '${short.isEmpty ? 'scorecard' : short}.pdf';
}

// ---------------------------------------------------------------------------

List<pw.Widget> _matchHeader(PdfText t, CricketMatch m) {
  final details = [
    if (m.ground.isNotEmpty) m.ground,
    if (m.scheduledAt != null) _date(m.scheduledAt!),
    '${m.overs} ${tr('Overs')}',
    if (m.round != null) '${tr('Round')} ${m.round}',
  ];
  final potm = m.awards['playerOfMatch'] as Map?;
  final tossWinner = m.tossWinnerId;
  return [
    t(m.title, size: 18, bold: true),
    pw.SizedBox(height: 2),
    t(details.join(' · '), color: _grey),
    if (tossWinner != null && m.tossDecision != null)
      t(
        '${tr('Toss')}: ${m.team(tossWinner).name}, '
        '${m.tossDecision == 'bat' ? tr('chose to bat') : tr('chose to bowl')}',
        color: _grey,
      ),
    pw.SizedBox(height: 8),
    if (m.status == MatchStatus.completed && m.resultText.isNotEmpty)
      t(m.resultText, size: 12, bold: true, color: _accent)
    else if (m.status == MatchStatus.abandoned)
      t(tr('Match abandoned'), size: 12, bold: true)
    else if (m.status == MatchStatus.live)
      t('${tr('Live')}: ${m.live['status'] ?? ''}', size: 12, bold: true),
    if (potm != null)
      t(
        '${tr('Player of the match')}: ${potm['name']} (${potm['points']} MVP pts)',
        bold: true,
      ),
  ];
}

List<pw.Widget> _innings(PdfText t, Map<String, dynamic> inn) {
  List<Map<String, dynamic>> list(String key) => [
    for (final e in (inn[key] as List?) ?? const [])
      Map<String, dynamic>.from(e as Map),
  ];
  final batters = list('batters');
  final bowlers = list('bowlers');
  final fow = (inn['fallOfWickets'] as List?) ?? const [];
  return [
    pw.SizedBox(height: 14),
    pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(left: pw.BorderSide(color: _accent, width: 3)),
        color: _shade,
      ),
      child: pw.Row(
        children: [
          pw.Expanded(child: t('${inn['team']}', size: 12, bold: true)),
          t(
            '${inn['runs']}/${inn['wickets']} (${inn['overs']} ov)',
            size: 12,
            bold: true,
          ),
        ],
      ),
    ),
    pw.SizedBox(height: 4),
    _table(
      t,
      widths: const [3, 4, 1, 1, 1, 1, 1.4],
      header: [tr('Batting'), '', 'R', 'B', '4s', '6s', 'SR'],
      rows: [
        for (final b in batters)
          [
            '${b['name']}',
            '${b['dismissal']}',
            '${b['runs']}',
            '${b['balls']}',
            '${b['fours']}',
            '${b['sixes']}',
            '${b['sr']}',
          ],
      ],
      boldColumn: 2,
      greyColumn: 1,
      leftColumns: 2,
    ),
    pw.SizedBox(height: 3),
    t('${tr('Extras')}: ${inn['extras']}', color: _grey),
    t(
      '${tr('Total')}: ${inn['runs']}/${inn['wickets']} (${inn['overs']} ov)',
      bold: true,
    ),
    pw.SizedBox(height: 6),
    _table(
      t,
      widths: const [7, 1.2, 1, 1, 1, 1.4],
      header: [tr('Bowling'), 'O', 'M', 'R', 'W', 'Econ'],
      rows: [
        for (final b in bowlers)
          [
            '${b['name']}',
            '${b['overs']}',
            '${b['maidens']}',
            '${b['runs']}',
            '${b['wickets']}',
            '${b['economy']}',
          ],
      ],
      boldColumn: 4,
    ),
    if (fow.isNotEmpty) ...[
      pw.SizedBox(height: 4),
      t(tr('Fall of wickets'), bold: true, size: 8),
      t(fow.join(', '), size: 8, color: _grey),
    ],
  ];
}

pw.Widget _resultRow(PdfText t, CricketMatch m) {
  final result = switch (m.status) {
    MatchStatus.completed => m.resultText,
    MatchStatus.abandoned => tr('Match abandoned'),
    MatchStatus.live => tr('Live'),
    MatchStatus.scheduled =>
      m.scheduledAt == null ? tr('Not started') : _date(m.scheduledAt!),
  };
  final scores = [
    for (final s in m.inningsSummaries.take(2))
      '${m.team(s.teamId).shortName.isEmpty ? m.team(s.teamId).name : m.team(s.teamId).shortName} '
          '${s.runs}/${s.wickets}',
  ].join('  ');
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 28,
          child: t(m.round == null ? '' : 'R${m.round}', color: _grey),
        ),
        pw.Expanded(flex: 5, child: t(m.title, bold: true)),
        pw.Expanded(flex: 3, child: t(scores)),
        pw.Expanded(flex: 5, child: t(result, color: _grey)),
      ],
    ),
  );
}

pw.Widget _heading(PdfText t, String text) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 14, bottom: 4),
  child: t(text, size: 12, bold: true, color: _accent),
);

pw.Widget _table(
  PdfText t, {
  required List<double> widths,
  required List<String> header,
  required List<List<String>> rows,
  int? boldColumn,
  int? greyColumn,
  int leftColumns = 1,
}) {
  pw.Widget cell(String s, int col, {bool head = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2.5),
    child: t(
      s,
      size: head ? 8 : 9,
      bold: head || col == boldColumn,
      color: head || col == greyColumn ? _grey : PdfColors.black,
      align: col < leftColumns ? pw.TextAlign.left : pw.TextAlign.right,
    ),
  );
  return pw.Table(
    columnWidths: {
      for (final (i, w) in widths.indexed) i: pw.FlexColumnWidth(w),
    },
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: _line, width: 0.5),
      bottom: pw.BorderSide(color: _line, width: 0.5),
    ),
    children: [
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _grey, width: 0.8)),
        ),
        children: [for (final (i, h) in header.indexed) cell(h, i, head: true)],
      ),
      for (final r in rows)
        pw.TableRow(children: [for (final (i, c) in r.indexed) cell(c, i)]),
    ],
  );
}

pw.Widget _footer(PdfText t, pw.Context ctx, String link) => pw.Container(
  margin: const pw.EdgeInsets.only(top: 12),
  child: pw.Row(
    children: [
      pw.Expanded(child: t(link, size: 7, color: _grey)),
      t('${ctx.pageNumber} / ${ctx.pagesCount}', size: 7, color: _grey),
    ],
  ),
);

String _date(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}
