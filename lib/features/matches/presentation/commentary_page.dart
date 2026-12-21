import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/matches/application/match_providers.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';
import 'package:cricket_app/features/streaming/domain/video_link.dart';
import 'package:cricket_app/features/streaming/presentation/video_sync.dart';

/// Which lines the commentary shows.
enum _Filter { all, highlights, key }

/// Ball-by-ball commentary for the whole match, newest first, in the app's
/// language. It is written by the engine from the balls, so a ball the
/// scorer fixes later gets a corrected line too. When the match has a
/// YouTube video with a start time, each line opens its ball in the video.
class CommentaryPage extends ConsumerStatefulWidget {
  const CommentaryPage({super.key, required this.matchId});

  final String matchId;

  @override
  ConsumerState<CommentaryPage> createState() => _CommentaryPageState();
}

class _CommentaryPageState extends ConsumerState<CommentaryPage> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final match = ref.watch(matchProvider(widget.matchId)).value;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Commentary'))),
      body: match == null
          ? const Center(child: CircularProgressIndicator())
          : AsyncView(
              provider: matchBallsProvider(widget.matchId),
              builder: (context, balls) => _list(context, match, balls),
            ),
    );
  }

  Widget _list(BuildContext context, CricketMatch m, List<Ball> balls) {
    final state = MatchScoring.stateFor(m, balls);
    final teamNames = {m.teamA.id: m.teamA.name, m.teamB.id: m.teamB.name};
    final lines = [
      for (final line in state.commentary.reversed)
        if (switch (_filter) {
          _Filter.all => true,
          _Filter.highlights => line.moments.isNotEmpty,
          _Filter.key => line.isKey,
        })
          line,
    ];
    final ballsBySeq = {for (final b in balls) b.seq: b};
    final lang = appLanguage.value;
    final text = Theme.of(context).textTheme;

    String inningsTitle(int index) {
      final inn = state.innings[index];
      final label = MatchSnapshot.inningsLabel(index);
      final team = teamNames[inn.battingTeamId] ?? '';
      return label.isEmpty ? '$team ${tr('innings')}' : '$team · ${tr(label)}';
    }

    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(
          spacing: 8,
          children: [
            for (final (filter, label) in [
              (_Filter.all, 'All balls'),
              (_Filter.highlights, 'Highlights'),
              (_Filter.key, 'Key moments'),
            ])
              ChoiceChip(
                label: Text(tr(label)),
                selected: _filter == filter,
                onSelected: (_) => setState(() => _filter = filter),
              ),
          ],
        ),
      ),
      if (m.hasVideoLinks)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(
            tr('Tap ▶ to watch a ball in the match video.'),
            style: text.bodySmall,
          ),
        ),
    ];
    if (lines.isEmpty) {
      children.add(
        EmptyState(
          tr(switch (_filter) {
            _Filter.all => 'No balls yet',
            _Filter.highlights => 'No highlights yet',
            _Filter.key => 'No key moments yet',
          }),
        ),
      );
    }
    int? lastInnings;
    for (final line in lines) {
      if (line.innings != lastInnings) {
        lastInnings = line.innings;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(inningsTitle(line.innings), style: text.titleMedium),
          ),
        );
      }
      final ball = ballsBySeq[line.seq];
      final second = ball == null ? null : m.videoSecondFor(ball);
      final link = ball == null ? null : m.videoLinkFor(ball);
      children.add(
        CommentaryTile(
          over: line.over,
          text: Commentary.resolve(line.text(lang), m.playerNames, teamNames),
          isKey: line.isKey,
          highlight: line.moments.isNotEmpty,
          videoTime: second == null ? null : VideoLink.clock(second),
          onPlay: link == null ? null : () => openVideoLink(context, link),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: children,
    );
  }
}

/// One commentary line: the over number in a circle, then the text. Key
/// moments (wickets, milestones, end of innings) are bold.
class CommentaryTile extends StatelessWidget {
  const CommentaryTile({
    super.key,
    required this.over,
    required this.text,
    this.isKey = false,
    this.highlight = false,
    this.videoTime,
    this.onPlay,
  });

  final String over;
  final String text;
  final bool isKey;

  /// Fours and sixes: shown in colour but not bold.
  final bool highlight;

  /// Where this ball is in the match video ("1:02:03"), shown with a play
  /// button when [onPlay] is set.
  final String? videoTime;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: isKey
            ? scheme.errorContainer
            : highlight
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        child: Text(over, style: const TextStyle(fontSize: 11)),
      ),
      title: Text(
        text,
        style: isKey ? const TextStyle(fontWeight: FontWeight.bold) : null,
      ),
      trailing: onPlay == null
          ? null
          : TextButton.icon(
              onPressed: onPlay,
              icon: const Icon(Icons.play_circle, color: Colors.red),
              label: Text(videoTime ?? ''),
            ),
    );
  }
}
