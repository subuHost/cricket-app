import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'package:cricket_app/app/config.dart';
import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/analytics.dart';
import 'package:cricket_app/core/widgets/common.dart';

/// A scorecard picture for WhatsApp: score, result, top performers and the
/// player of the match, drawn from the match's snapshot maps.
class ShareCardPage extends StatefulWidget {
  const ShareCardPage({super.key, required this.match});

  final CricketMatch match;

  @override
  State<ShareCardPage> createState() => _ShareCardPageState();
}

class _ShareCardPageState extends State<ShareCardPage> {
  final _key = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final boundary =
          _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final m = widget.match;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              data!.buffer.asUint8List(),
              mimeType: 'image/png',
              name: 'scorecard.png',
            ),
          ],
          text:
              '🏏 ${m.title}\n${tr('Full scorecard')}: ${AppConfig.scorecardUrl(m.id)}',
        ),
      );
      Analytics.log('scorecard_shared');
    } catch (e) {
      if (mounted) showMessage(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Share scorecard'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: RepaintBoundary(
            key: _key,
            child: ScoreCardImage(match: widget.match),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _share,
        icon: const Icon(Icons.share),
        label: Text(tr('Share on WhatsApp')),
      ),
    );
  }
}

/// The picture itself. Fixed width so it looks the same on every phone.
class ScoreCardImage extends StatelessWidget {
  const ScoreCardImage({super.key, required this.match});

  final CricketMatch match;

  static const _green = Color(0xFF1E6F3E);

  List<Map<String, dynamic>> _list(Object? raw) => ((raw as List?) ?? const [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  @override
  Widget build(BuildContext context) {
    final m = match;
    final innings = _list(m.scorecard['innings']);
    final potm = m.awards['playerOfMatch'] as Map?;
    final status = m.status == MatchStatus.completed
        ? m.resultText
        : '${m.live['status'] ?? ''}';
    const white = TextStyle(color: Colors.white);
    return SizedBox(
      width: 360,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: _green,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.status == MatchStatus.live ? '● LIVE' : 'RESULT',
                    style: white.copyWith(
                      fontSize: 12,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    m.title,
                    style: white.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (m.ground.isNotEmpty)
                    Text(
                      '${m.ground} · ${m.overs} overs',
                      style: white.copyWith(fontSize: 12),
                    ),
                ],
              ),
            ),
            for (final inn in innings)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${inn['team']}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${inn['runs']}/${inn['wickets']}',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text('  (${inn['overs']})'),
                      ],
                    ),
                    for (final b
                        in (_list(inn['batters'])..sort(
                              (x, y) => (y['runs'] as num).compareTo(
                                x['runs'] as num,
                              ),
                            ))
                            .take(2))
                      _line('${b['name']}', '${b['runs']} (${b['balls']})'),
                    for (final b
                        in (_list(inn['bowlers'])..sort(
                              (x, y) => (y['wickets'] as num).compareTo(
                                x['wickets'] as num,
                              ),
                            ))
                            .take(2))
                      _line(
                        '${b['name']}',
                        '${b['wickets']}-${b['runs']} (${b['overs']})',
                        muted: true,
                      ),
                    const Divider(),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                status,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _green,
                ),
              ),
            ),
            if (potm != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.emoji_events, color: Color(0xFFB45309)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${tr('Player of the match')}: ${potm['name']} (${potm['points']} pts)',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            if (m.sponsorName.isNotEmpty || m.sponsorLogo.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    if (m.sponsorLogo.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Image.memory(
                          base64Decode(m.sponsorLogo),
                          height: 32,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        'Sponsored by ${m.sponsorName}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Container(
              color: const Color(0xFFF1F5F9),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                AppConfig.scorecardBaseUrl.replaceFirst('https://', ''),
                style: const TextStyle(fontSize: 11, color: Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(String name, String value, {bool muted = false}) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: TextStyle(color: muted ? Colors.black54 : Colors.black87),
          ),
        ),
        Text(
          value,
          style: TextStyle(color: muted ? Colors.black54 : Colors.black87),
        ),
      ],
    ),
  );
}
