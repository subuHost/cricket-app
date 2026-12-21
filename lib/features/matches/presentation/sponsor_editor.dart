import 'package:cricket_app/core/providers.dart';

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/widgets/common.dart';

/// Picks a logo from the gallery and shrinks it to at most 200 px, returned
/// as base64 PNG. Small enough to keep inside the match document, so no
/// paid file storage is needed.
Future<String?> pickSponsorLogo() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final probe = await ui.instantiateImageCodec(bytes);
  final frame = await probe.getNextFrame();
  final w = frame.image.width;
  final h = frame.image.height;
  frame.image.dispose();
  const maxSide = 200;
  final scale = w > h ? maxSide / w : maxSide / h;
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: scale < 1 ? (w * scale).round() : w,
    targetHeight: scale < 1 ? (h * scale).round() : h,
  );
  final small = (await codec.getNextFrame()).image;
  final png = await small.toByteData(format: ui.ImageByteFormat.png);
  small.dispose();
  final data = png!.buffer.asUint8List();
  if (data.length > 150 * 1024) {
    throw 'This logo is too detailed. Please pick a simpler image.';
  }
  return base64Encode(data);
}

/// Logo preview with Change / Remove buttons, used in sponsor forms.
class SponsorLogoField extends StatelessWidget {
  const SponsorLogoField({
    super.key,
    required this.logo,
    required this.onChanged,
  });

  final String logo;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.black12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: logo.isEmpty
                ? const Icon(Icons.image_outlined)
                : Image.memory(base64Decode(logo), fit: BoxFit.contain),
          ),
          const SizedBox(width: 12),
          TextButton(
            onPressed: () async {
              try {
                final picked = await pickSponsorLogo();
                if (picked != null) onChanged(picked);
              } catch (e) {
                if (context.mounted) showMessage(context, e.toString());
              }
            },
            child: Text(
              logo.isEmpty ? tr('Add sponsor logo') : tr('Change logo'),
            ),
          ),
          if (logo.isNotEmpty)
            TextButton(
              onPressed: () => onChanged(''),
              child: Text(tr('Remove')),
            ),
        ],
      ),
    );
  }
}

/// Lets the organiser set the sponsor for one match.
Future<void> editMatchSponsor(BuildContext context, CricketMatch m) async {
  final name = TextEditingController(text: m.sponsorName);
  final text = TextEditingController(text: m.sponsorText);
  var logo = m.sponsorLogo;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(tr('Sponsor')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(labelText: tr('Sponsor')),
              ),
              TextField(
                controller: text,
                decoration: InputDecoration(labelText: tr('Sponsor message')),
              ),
              SponsorLogoField(
                logo: logo,
                onChanged: (v) => setLocal(() => logo = v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Save')),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  await runSafely(
    context,
    () => context.read(matchRepositoryProvider).updateMatchFields(m.id, {
      'sponsorName': name.text.trim(),
      'sponsorText': text.text.trim(),
      'sponsorLogo': logo,
    }),
  );
}
