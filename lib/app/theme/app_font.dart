import 'dart:io';

import 'package:flutter/services.dart';

class AppFont {
  const AppFont._();

  static bool system = false;
  static String? _loaded;
  static String? _source;
  static int _count = 0;

  static String? of(String family) => system ? _loaded : family;

  static Future<bool> use(bool on, String custom) async {
    system = on;
    final source = on ? custom : null;
    if (source == _source) return false;
    _source = source;
    _loaded = null;
    if (source == null) return true;
    final file = source.isEmpty ? _deviceFont() : File(source);
    if (file == null || !file.existsSync()) return true;
    try {
      final bytes = await file.readAsBytes();
      if (_source != source) return false;
      final name = 'StreakFont${_count++}';
      final loader = FontLoader(name)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      if (_source == source) _loaded = name;
    } catch (_) {}
    return true;
  }

  static File? _deviceFont() {
    if (!Platform.isAndroid) return null;
    try {
      final match = RegExp('oneuisans|samsungone', caseSensitive: false);
      final files = Directory('/system/fonts')
          .listSync()
          .whereType<File>()
          .where((f) => match.hasMatch(_name(f)))
          .toList()
        ..sort((a, b) => _rank(a).compareTo(_rank(b)));
      return files.isEmpty ? null : files.first;
    } catch (_) {
      return null;
    }
  }

  static String _name(File file) =>
      file.path.split(Platform.pathSeparator).last.toLowerCase();

  static int _rank(File file) {
    final name = _name(file);
    var rank = 0;
    if (RegExp('kr|jp|sc|tc|cn|hk').hasMatch(name.replaceAll('oneuisans', ''))) {
      rank += 4;
    }
    if (!name.contains('vf') && !name.contains('regular')) rank += 1;
    return rank;
  }
}
