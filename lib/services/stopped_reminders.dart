import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/utils/app_dirs.dart';

class StoppedReminders {
  const StoppedReminders._();

  static File get _file => File('$dataPath/stopped_reminders.json');

  static Set<String> _today() {
    if (dataPath.isEmpty) return {};
    try {
      if (!_file.existsSync()) return {};
      final saved = jsonDecode(_file.readAsStringSync()) as Map;
      if (saved['day'] != AppClock.today().dayKey) return {};
      return Set<String>.from(saved['habits'] as List);
    } catch (e) {
      debugPrint('Stopped reminders unreadable: $e');
      return {};
    }
  }

  static bool has(String habitId) => _today().contains(habitId);

  static void add(String habitId) => _write(_today()..add(habitId));

  static void remove(String habitId) {
    final habits = _today();
    if (habits.remove(habitId)) _write(habits);
  }

  static void _write(Set<String> habits) {
    if (dataPath.isEmpty) return;
    try {
      _file.writeAsStringSync(
        jsonEncode({'day': AppClock.today().dayKey, 'habits': [...habits]}),
        flush: true,
      );
    } catch (e) {
      debugPrint('Could not stop the reminders: $e');
    }
  }
}
