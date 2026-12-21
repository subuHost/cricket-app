import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/providers.dart';

/// Shows a logo saved with `LogoRepository`, or [placeholder] while loading
/// and when there is none.
class LogoImage extends StatefulWidget {
  const LogoImage(
    this.logoId, {
    super.key,
    this.width,
    this.height,
    this.placeholder = const SizedBox.shrink(),
  });

  final String logoId;
  final double? width;
  final double? height;
  final Widget placeholder;

  @override
  State<LogoImage> createState() => _LogoImageState();
}

class _LogoImageState extends State<LogoImage> {
  late Future<Uint8List?> _bytes = _load();

  Future<Uint8List?> _load() =>
      context.read(logoRepositoryProvider).load(widget.logoId);

  @override
  void didUpdateWidget(LogoImage old) {
    super.didUpdateWidget(old);
    if (old.logoId != widget.logoId) _bytes = _load();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null) return widget.placeholder;
        return Image.memory(
          bytes,
          width: widget.width,
          height: widget.height,
          fit: BoxFit.contain,
          gaplessPlayback: true,
        );
      },
    );
  }
}
