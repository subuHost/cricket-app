import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One piece of text drawn as a picture, with its size in PDF points.
class RasterText {
  const RasterText(this.png, this.width, this.height);

  final Uint8List png;
  final double width;
  final double height;
}

/// Draws a piece of text as a PNG. The app uses [FlutterTextRasterizer];
/// tests pass a fake.
abstract class TextRasterizer {
  Future<RasterText> rasterize(
    String text,
    double size,
    bool bold,
    PdfColor color,
  );
}

/// Writes text into a PDF.
///
/// The `pdf` package draws Latin text well, but it cannot join Hindi or
/// Marathi letters (matras and conjuncts come out in the wrong order). So
/// text with any letter outside Latin-1 (Devanagari, emoji, ...) is drawn
/// by Flutter, which shapes it like the rest of the app, and put in the PDF
/// as a small picture. Everything else stays real, searchable PDF text.
class PdfText {
  PdfText._(this._images);

  final Map<_Key, RasterText> _images;
  final Set<_Key> _missing = {};

  static bool isPlain(String s) => s.runes.every((r) => r < 256);

  pw.Widget call(
    String text, {
    double size = 9,
    bool bold = false,
    PdfColor color = PdfColors.black,
    pw.TextAlign align = pw.TextAlign.left,
  }) {
    if (isPlain(text)) {
      return pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      );
    }
    final key = _Key(text, size, bold, color.toInt());
    final image = _images[key];
    if (image == null) {
      _missing.add(key);
      return pw.SizedBox(height: size * 1.2);
    }
    final alignment = align == pw.TextAlign.right
        ? pw.Alignment.centerRight
        : pw.Alignment.centerLeft;
    // Align takes the width it is given (a table cell, an Expanded), like
    // real text does, and shrinks the picture if the space is too narrow.
    return pw.Align(
      alignment: alignment,
      child: pw.Image(
        pw.MemoryImage(image.png),
        width: image.width,
        height: image.height,
        fit: pw.BoxFit.scaleDown,
        alignment: alignment,
      ),
    );
  }

  /// Builds the PDF. [build] adds pages to the document and writes all text
  /// through the [PdfText] it is given. It runs once to find the text that
  /// must be drawn as pictures and, if there is any, once more with them.
  static Future<Uint8List> render(
    void Function(pw.Document doc, PdfText text) build, {
    TextRasterizer? rasterizer,
    String title = '',
  }) async {
    pw.Document newDoc() => pw.Document(title: title, creator: 'Cricket App');

    var text = PdfText._({});
    var doc = newDoc();
    build(doc, text);
    final firstPass = await doc.save();
    if (text._missing.isEmpty) return firstPass;

    final r = rasterizer ?? const FlutterTextRasterizer();
    final images = <_Key, RasterText>{
      for (final k in text._missing)
        k: await r.rasterize(k.text, k.size, k.bold, PdfColor.fromInt(k.color)),
    };
    text = PdfText._(images);
    doc = newDoc();
    build(doc, text);
    return doc.save();
  }
}

class _Key {
  const _Key(this.text, this.size, this.bold, this.color);

  final String text;
  final double size;
  final bool bold;
  final int color;

  @override
  bool operator ==(Object other) =>
      other is _Key &&
      other.text == text &&
      other.size == size &&
      other.bold == bold &&
      other.color == color;

  @override
  int get hashCode => Object.hash(text, size, bold, color);
}

/// Draws text with Flutter's own text engine, at 4 times the PDF size so it
/// stays sharp when printed. Uses the phone's fonts (Android has Noto Sans
/// Devanagari built in).
class FlutterTextRasterizer implements TextRasterizer {
  const FlutterTextRasterizer();

  static const _scale = 4.0;

  @override
  Future<RasterText> rasterize(
    String text,
    double size,
    bool bold,
    PdfColor color,
  ) async {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size * _scale,
          color: Color(color.toInt()),
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = painter.width.ceil().clamp(1, 8000);
    final h = painter.height.ceil().clamp(1, 8000);
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), Offset.zero);
    final image = await recorder.endRecording().toImage(w, h);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    painter.dispose();
    return RasterText(data!.buffer.asUint8List(), w / _scale, h / _scale);
  }
}
