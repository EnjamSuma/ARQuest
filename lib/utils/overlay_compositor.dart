import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

const overlayIds = ['badge', 'frame', 'stamp'];

/// Draws the chosen overlay onto the captured photo and returns PNG bytes.
Future<Uint8List> compositeOverlay(Uint8List photo, String overlayId, String caption) async {
  final codec = await ui.instantiateImageCodec(photo);
  final img = (await codec.getNextFrame()).image;
  final w = img.width.toDouble(), h = img.height.toDouble();
  final s = w / 400; // scale unit so overlays look the same at any resolution
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawImage(img, Offset.zero, Paint());

  void text(String t, Offset o, double size, Color color, {double maxW = 0, TextAlign align = TextAlign.left}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 2,
      ellipsis: '...',
    )..layout(maxWidth: maxW > 0 ? maxW : w);
    tp.paint(c, o);
  }

  switch (overlayId) {
    case 'frame':
      c.drawRect(Rect.fromLTWH(9 * s, 9 * s, w - 18 * s, h - 18 * s),
          Paint()..style = PaintingStyle.stroke..strokeWidth = 18 * s..color = Colors.teal);
      c.drawRect(Rect.fromLTWH(0, h - 70 * s, w, 70 * s), Paint()..color = Colors.teal);
      text(caption, Offset(24 * s, h - 56 * s), 28 * s, Colors.white, maxW: w - 48 * s);
    case 'stamp':
      final center = Offset(w - 110 * s, 110 * s);
      c.drawCircle(center, 80 * s, Paint()..color = Colors.white.withValues(alpha: 0.85));
      c.drawCircle(center, 80 * s, Paint()..style = PaintingStyle.stroke..strokeWidth = 6 * s..color = Colors.teal);
      text('ARQuest', center.translate(-60 * s, -22 * s), 26 * s, Colors.teal, maxW: 120 * s, align: TextAlign.center);
      text('FOUND', center.translate(-60 * s, 8 * s), 22 * s, Colors.black87, maxW: 120 * s, align: TextAlign.center);
    default:
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(16 * s, 16 * s, w - 32 * s, 64 * s), Radius.circular(12 * s)),
          Paint()..color = Colors.black.withValues(alpha: 0.6));
      text('ARQuest: $caption', Offset(32 * s, 30 * s), 26 * s, Colors.white, maxW: w - 64 * s);
  }

  final out = await rec.endRecording().toImage(img.width, img.height);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}