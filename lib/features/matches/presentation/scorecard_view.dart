import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/matches/presentation/commentary_page.dart';
import 'package:cricket_app/features/matches/presentation/match_charts.dart';

/// Live score and full scorecard, built from the snapshot maps on the match
/// document (the same data the web scorecard page shows).
class ScorecardView extends StatelessWidget {
  const ScorecardView({super.key, required this.match});

  final CricketMatch match;

  @override
  Widget build(BuildContext context) {
    final live = match.live;
    final card = match.scorecard;
    final innings = (card['innings'] as List?) ?? const [];
    final text = Theme.of(context).textTheme;
    final recent = (live['recent'] as List?) ?? const [];

    if (live.isEmpty && innings.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(
            match.status == MatchStatus.scheduled
                ? 'The match has not started yet.'
                : match.resultText,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (live.isNotEmpty)
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${live['battingTeam']}', style: text.titleMedium),
                      const SizedBox(width: 12),
                      Text(
                        '${live['runs']}/${live['wickets']}',
                        style: text.displaySmall,
                      ),
                      const SizedBox(width: 8),
                      Text('(${live['overs']}/${live['maxOvers']})'),
                    ],
                  ),
                  Text(
                    match.status == MatchStatus.completed
                        ? match.resultText
                        : '${live['status'] ?? ''}',
                    style: text.bodyLarge,
                  ),
                  if (match.status == MatchStatus.live) ...[
                    const SizedBox(height: 8),
                    for (final key in ['striker', 'nonStriker'])
                      if (live[key] != null)
                        Text(
                          '${live[key]['name']}${key == 'striker' ? ' *' : ''}  '
                          '${live[key]['runs']} (${live[key]['balls']})',
                        ),
                    if (live['bowler'] != null)
                      Text(
                        '${live['bowler']['name']}  ${live['bowler']['figures']}',
                      ),
                    if (live['partnership'] is Map)
                      Text(
                        '${tr('Partnership')}: ${live['partnership']['runs']} '
                        '(${live['partnership']['balls']})',
                        style: text.bodySmall,
                      ),
                    const SizedBox(height: 6),
                    Text(
                      '${tr('This over')}: ${((live['thisOver'] as List?) ?? []).join('  ')}',
                    ),
                  ],
                  if (recent.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Divider(),
                    for (final raw in recent.take(3))
                      () {
                        final line = Map<String, dynamic>.from(raw as Map);
                        return CommentaryTile(
                          over: '${line['over'] ?? ''}',
                          text:
                              '${line[appLanguage.value] ?? line['en'] ?? ''}',
                          isKey: line['key'] == true,
                        );
                      }(),
                  ],
                ],
              ),
            ),
          ),
        for (final raw in innings)
          _InningsCard(innings: Map<String, dynamic>.from(raw as Map)),
        MatchCharts(
          innings: [
            for (final raw in innings) Map<String, dynamic>.from(raw as Map),
          ],
        ),
      ],
    );
  }
}

class _InningsCard extends StatelessWidget {
  const _InningsCard({required this.innings});

  final Map<String, dynamic> innings;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final batters = (innings['batters'] as List?) ?? const [];
    final bowlers = (innings['bowlers'] as List?) ?? const [];
    final fow = (innings['fallOfWickets'] as List?) ?? const [];
    final partnerships = [
      for (final raw in (innings['partnerships'] as List?) ?? const [])
        Map<String, dynamic>.from(raw as Map),
    ];
    TableRow header(List<String> cells) => TableRow(
      children: [
        for (final c in cells)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(c, style: text.labelSmall),
          ),
      ],
    );

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ExpansionTile(
        initiallyExpanded: true,
        title: Text(
          '${innings['team']}  ${innings['runs']}/${innings['wickets']} (${innings['overs']})',
          style: text.titleMedium,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Table(
            columnWidths: const {
              0: FlexColumnWidth(4),
              1: FlexColumnWidth(1),
              2: FlexColumnWidth(1),
              3: FlexColumnWidth(1),
              4: FlexColumnWidth(1),
              5: FlexColumnWidth(1.4),
            },
            children: [
              header([tr('Batting'), 'R', 'B', '4s', '6s', 'SR']),
              for (final raw in batters)
                () {
                  final b = Map<String, dynamic>.from(raw as Map);
                  return TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${b['name']}'),
                            Text('${b['dismissal']}', style: text.bodySmall),
                          ],
                        ),
                      ),
                      Text(
                        '${b['runs']}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text('${b['balls']}'),
                      Text('${b['fours']}'),
                      Text('${b['sixes']}'),
                      Text('${b['sr']}'),
                    ],
                  );
                }(),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Extras: ${innings['extras']}', style: text.bodySmall),
          ),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(4),
              1: FlexColumnWidth(1.2),
              2: FlexColumnWidth(1),
              3: FlexColumnWidth(1),
              4: FlexColumnWidth(1),
              5: FlexColumnWidth(1.4),
            },
            children: [
              header([tr('Bowling'), 'O', 'M', 'R', 'W', 'Econ']),
              for (final raw in bowlers)
                () {
                  final b = Map<String, dynamic>.from(raw as Map);
                  return TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text('${b['name']}'),
                      ),
                      Text('${b['overs']}'),
                      Text('${b['maidens']}'),
                      Text('${b['runs']}'),
                      Text(
                        '${b['wickets']}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text('${b['economy']}'),
                    ],
                  );
                }(),
            ],
          ),
          if (fow.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Fall of wickets: ${fow.join(', ')}',
                style: text.bodySmall,
              ),
            ),
          if (partnerships.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: PartnershipList(partnerships: partnerships),
            ),
        ],
      ),
    );
  }
}
