import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:streak/core/utils/app_dirs.dart';

class ErrorLog {
  const ErrorLog._();

  static const maxEntries = 50;
  static const _maxError = 400;
  static const _maxFrames = 14;

  static final List<Map<String, String>> _entries = [];
  static File? _file;
  static String _version = '';

  static bool get isEmpty => _entries.isEmpty;

  static int get length => _entries.length;

  static void install() {
    final before = FlutterError.onError;
    FlutterError.onError = (details) {
      before?.call(details);
      add(details.exception, details.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      add(error, stack);
      return false;
    };
  }

  static Future<void> open() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _version = '${info.version}+${info.buildNumber}';
      for (final entry in _entries) {
        entry['version'] = _version;
      }
      final file = File('${(await appDataDir()).path}/error_log.json');
      _entries.insertAll(0, _read(file));
      _file = file;
      await _addExits();
      if (_entries.isNotEmpty) _save();
    } catch (e) {
      debugPrint('Error log unavailable: $e');
    }
  }

  static List<Map<String, String>> _read(File file) {
    try {
      if (!file.existsSync()) return [];
      return [
        for (final entry in jsonDecode(file.readAsStringSync()) as List)
          Map<String, String>.from(entry as Map),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _addExits() async {
    if (!Platform.isAndroid) return;
    try {
      final exits = await const MethodChannel('streak/app_icon')
          .invokeListMethod<Map<Object?, Object?>>('takeCrashes');
      for (final exit in exits ?? const <Map<Object?, Object?>>[]) {
        _put(
          DateTime.fromMillisecondsSinceEpoch(exit['at']! as int),
          exit['error']! as String,
          exit['stack'] as String? ?? '',
        );
      }
    } catch (e) {
      debugPrint('Previous crashes unavailable: $e');
    }
  }

  static void add(Object error, StackTrace? stack) {
    final text = error is FormatException
        ? 'FormatException: ${error.message}'
        : '$error';
    _put(DateTime.now(), text, '${stack ?? ''}');
    _save();
  }

  static void _put(DateTime at, String error, String stack) {
    final text = _plain(error.trim());
    final short =
        text.length > _maxError ? '${text.substring(0, _maxError)}...' : text;
    final frames =
        _plain(stack.trim()).split('\n').take(_maxFrames).join('\n');
    _entries.removeWhere(
      (entry) => entry['error'] == short && entry['stack'] == frames,
    );
    _entries.add({
      'at': at.toIso8601String(),
      'version': _version,
      'error': short,
      'stack': frames,
    });
    _entries.sort((a, b) => a['at']!.compareTo(b['at']!));
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
  }

  static String _plain(String text) {
    final home =
        Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '';
    return home.length < 4 ? text : text.replaceAll(home, '~');
  }

  static void _save() {
    try {
      _file?.writeAsStringSync(jsonEncode(_entries), flush: true);
    } catch (e) {
      debugPrint('Could not write the error log: $e');
    }
  }

  static void clear() {
    _entries.clear();
    try {
      if (_file?.existsSync() ?? false) _file!.deleteSync();
    } catch (e) {
      debugPrint('Could not clear the error log: $e');
    }
  }

  static String get text => [
        'Streak $_version',
        '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
        for (final entry in _entries.reversed)
          [
            '',
            '${entry['at']!.split('.').first}  ${entry['version']}',
            entry['error'],
            if (entry['stack']!.isNotEmpty) entry['stack'],
          ].join('\n'),
      ].join('\n');
}
