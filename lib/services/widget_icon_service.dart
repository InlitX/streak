import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/icons/habit_icons.dart';

class WidgetIconService {
  const WidgetIconService._();

  static const _canvas = 96;
  static const _badgeCanvas = 192;
  static const _photoCanvas = 128;

  static Directory? _dir;
  static final _paths = <String, String>{};

  static Future<Map<String, String>> resolve(
    Iterable<String> glyphs, {
    bool render = true,
  }) async {
    final out = <String, String>{};
    for (final glyph in glyphs.toSet()) {
      final path = await _pathFor(glyph, render);
      if (path != null) out[glyph] = path;
    }
    return out;
  }

  static Future<Map<String, String>> photos(
    Iterable<String> sources, {
    bool render = true,
  }) async {
    final out = <String, String>{};
    for (final source in sources.toSet()) {
      if (source.isEmpty) continue;
      final path = await _photoFor(source, render, round: false);
      if (path != null) out[source] = path;
    }
    return out;
  }

  static Future<String?> _photoFor(
    String source,
    bool render, {
    required bool round,
  }) async {
    final kind = round ? 'dot' : 'photo';
    final cached = _paths['$kind:$source'];
    if (cached != null) return cached;
    try {
      final name = source.replaceAll(r'\', '/').split('/').last.split('.').first;
      final file = File('${(await _iconDir()).path}/${kind}_$name.png');
      if (!file.existsSync()) {
        if (!render || !File(source).existsSync()) return null;
        final bytes = await _renderPhoto(source, round);
        if (bytes == null) return null;
        await file.writeAsBytes(bytes);
      }
      _paths['$kind:$source'] = file.path;
      return file.path;
    } catch (_) {
      return null;
    }
  }

  static Future<List<int>?> _renderPhoto(String source, bool round) async {
    const side = _photoCanvas;
    final codec = await ui.instantiateImageCodec(
      await File(source).readAsBytes(),
      targetWidth: side,
      targetHeight: side,
    );
    final photo = (await codec.getNextFrame()).image;
    codec.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const box = Rect.fromLTWH(0, 0, side * 1.0, side * 1.0);
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        box,
        Radius.circular(round ? side / 2 : side * 12 / 42),
      ),
    );
    canvas.drawImage(photo, Offset.zero, Paint());
    final picture = recorder.endRecording();
    final image = await picture.toImage(side, side);
    picture.dispose();
    photo.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  static Future<String?> badge(
    String glyph,
    int color, {
    String photo = '',
  }) async {
    if (photo.isNotEmpty) {
      final dot = await _photoFor(photo, true, round: true);
      if (dot != null) return dot;
    }
    if (glyph.isEmpty) return null;
    final key = 'badge_${_keyFor(glyph)}_${color.toRadixString(16)}';
    final cached = _paths[key];
    if (cached != null) return cached;

    try {
      final dir = await _iconDir();
      final file = File('${dir.path}/$key.png');
      if (!file.existsSync()) {
        final bytes = await _renderBadge(glyph, color);
        if (bytes == null) return null;
        await file.writeAsBytes(bytes);
      }
      _paths[key] = file.path;
      return file.path;
    } catch (_) {
      return null;
    }
  }

  static Future<List<int>?> _renderBadge(String glyph, int color) async {
    try {
      const size = _badgeCanvas;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawCircle(
        const Offset(size / 2, size / 2),
        size / 2,
        Paint()..color = Color(color),
      );

      final isIcon = HabitIcons.isIcon(glyph);
      final icon = isIcon ? HabitIcons.resolve(glyph) : null;
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        text: TextSpan(
          text: isIcon ? String.fromCharCode(icon!.codePoint) : glyph,
          style: TextStyle(
            inherit: false,
            color: Colors.white,
            fontSize: size * (isIcon ? 0.52 : 0.48),
            fontFamily: icon?.fontFamily,
            package: icon?.fontPackage,
            height: 1.0,
          ),
        ),
      )..layout();
      painter.paint(
        canvas,
        Offset((size - painter.width) / 2, (size - painter.height) / 2),
      );

      final image = await recorder.endRecording().toImage(size, size);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _pathFor(String glyph, bool render) async {
    if (glyph.isEmpty) return null;
    final cached = _paths[glyph];
    if (cached != null) return cached;

    try {
      final dir = await _iconDir();
      final file = File('${dir.path}/${_keyFor(glyph)}.png');
      if (!file.existsSync()) {
        if (!render) return null;
        final bytes = await _render(glyph);
        if (bytes == null) return null;
        await file.writeAsBytes(bytes);
      }
      _paths[glyph] = file.path;
      return file.path;
    } catch (_) {
      return null;
    }
  }

  static Future<Directory> _iconDir() async {
    final cached = _dir;
    if (cached != null) return cached;
    final docs = await appDataDir();
    final dir = Directory('${docs.path}/widget_icons');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    _dir = dir;
    return dir;
  }

  static String _keyFor(String glyph) {
    if (HabitIcons.isIcon(glyph)) return glyph;
    return glyph.runes.map((r) => r.toRadixString(16)).join('_');
  }

  static Future<List<int>?> _render(String glyph) async {
    final isIcon = HabitIcons.isIcon(glyph);
    final icon = isIcon ? HabitIcons.resolve(glyph) : null;

    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      text: TextSpan(
        text: isIcon ? String.fromCharCode(icon!.codePoint) : glyph,
        style: TextStyle(
          inherit: false,
          color: Colors.white,
          fontSize: _canvas * (isIcon ? 0.86 : 0.78),
          fontFamily: icon?.fontFamily,
          package: icon?.fontPackage,
          height: 1.0,
        ),
      ),
    )..layout();

    final recorder = ui.PictureRecorder();
    painter.paint(
      Canvas(recorder),
      Offset((_canvas - painter.width) / 2, (_canvas - painter.height) / 2),
    );

    final image = await recorder.endRecording().toImage(_canvas, _canvas);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }
}
