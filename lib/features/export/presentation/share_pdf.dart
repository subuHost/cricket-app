import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'package:cricket_app/app/config.dart';
import 'package:cricket_app/core/analytics.dart';
import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/export/data/scorecard_pdf.dart';

/// Makes the match scorecard PDF and opens the share sheet (WhatsApp,
/// Drive, Files, print ...).
Future<void> shareScorecardPdf(BuildContext context, CricketMatch m) => _share(
  context,
  build: () => buildScorecardPdf(m),
  fileName: pdfFileName(m.title),
  text:
      '🏏 ${m.title}\n${tr('Full scorecard')}: ${AppConfig.scorecardUrl(m.id)}',
  event: 'scorecard_pdf_shared',
);

/// Makes the tournament PDF (points table, results, top players) and opens
/// the share sheet.
Future<void> shareTournamentPdf(
  BuildContext context,
  Tournament t,
  List<CricketMatch> matches,
) => _share(
  context,
  build: () => buildTournamentPdf(t, matches),
  fileName: pdfFileName(t.name),
  text:
      '🏆 ${t.name}\n${tr('Fixtures, points table and top players')}: '
      '${AppConfig.tournamentUrl(t.id)}',
  event: 'tournament_pdf_shared',
);

Future<void> _share(
  BuildContext context, {
  required Future<Uint8List> Function() build,
  required String fileName,
  required String text,
  required String event,
}) async {
  showMessage(context, tr('Making PDF...'));
  final ok = await runSafely(context, () async {
    final bytes = await build();
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(bytes, mimeType: 'application/pdf', name: fileName),
        ],
        fileNameOverrides: [fileName],
        text: text,
      ),
    );
  });
  if (ok) Analytics.log(event);
  if (context.mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
}
