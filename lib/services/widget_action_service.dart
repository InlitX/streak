import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/completion_ops.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/habit_links.dart';
import 'package:streak/features/habits/data/todo_credit.dart';
import 'package:streak/features/todos/data/todo.dart';
import 'package:streak/services/home_widget_service.dart';
import 'package:streak/services/notification_service.dart';
import 'package:uuid/uuid.dart';

class WidgetActionService {
  const WidgetActionService._();

  static const _queueKey = 'pending_actions';

  static Future<bool> drain(
    Map<String, Habit> habits, {
    List<Todo> todos = const [],
  }) async {
    await HomeWidgetService.prepare();
    final pending = await _read();
    if (pending.isEmpty) return false;
    await _clear(pending.length);

    final today = AppClock.now();
    final quiet = {
      for (final habit in habits.values)
        if (habit.reminders.isNotEmpty)
          habit.id: habit.silencesRemindersOn(today),
    };
    final touched = <String>{};
    final ticked = <Todo>[];
    for (final raw in pending) {
      try {
        final uri = Uri.parse(raw);
        if (uri.queryParameters.containsKey('todoId')) {
          final id = uri.queryParameters['todoId'];
          final before = todos.where((todo) => todo.id == id).firstOrNull;
          final changed = _applyTodo(todos, uri);
          ticked.addAll(changed);
          if (changed.isNotEmpty) {
            touched.addAll(TodoCredit.apply(
              habits,
              todos,
              before: changed.length > 1 ? null : before,
              after: changed.last,
            ));
          }
          continue;
        }
        if (HabitLinks.marksHabit(uri)) {
          final id = _applyLink(habits, uri);
          if (id != null) touched.add(id);
          continue;
        }
        final id = _apply(habits, uri);
        if (id != null) touched.add(id);
      } catch (e) {
        debugPrint('Widget action skipped ($raw): $e');
      }
    }

    for (final id in touched) {
      final habit = habits[id];
      if (habit == null) continue;
      await LocalStore.writeHabit(habit);
      final before = quiet[id];
      if (before == null ||
          (!habit.fromLastDone &&
              !habit.followsMisses &&
              before == habit.silencesRemindersOn(today))) {
        continue;
      }
      try {
        await NotificationService().scheduleFor(habit);
        await NotificationService().dismissShown(habit);
      } catch (e) {
        debugPrint('Widget reminder refresh skipped ($id): $e');
      }
    }
    for (final todo in ticked) {
      await LocalStore.writeTodo(todo);
      await NotificationService().scheduleTodo(todo);
    }
    return touched.isNotEmpty || ticked.isNotEmpty;
  }

  static List<Todo> _applyTodo(List<Todo> todos, Uri uri) {
    final id = uri.queryParameters['todoId'];
    if (id == null) return const [];
    final index = todos.indexWhere((todo) => todo.id == id);
    if (index == -1 || todos[index].blocksManualCheck) return const [];

    if (!todos[index].done && todos[index].repeats) {
      final next = todos[index].nextTime(AppClock.today());
      final record = todos[index].doneRecord(const Uuid().v4(), DateTime.now());
      todos[index] = next;
      todos.add(record);
      return [next, record];
    }

    final done = !todos[index].done;
    final updated = todos[index].copyWith(
      done: done,
      doneAt: done ? DateTime.now() : null,
      clearDoneAt: !done,
    );
    todos[index] = updated;
    return [updated];
  }

  static Future<List<String>> _read() async {
    if (!hasHomeWidgets) return const [];
    try {
      final raw = await HomeWidget.getWidgetData<String>(_queueKey);
      if (raw == null || raw.isEmpty) return const [];
      return (json.decode(raw) as List).cast<String>();
    } catch (e) {
      debugPrint('Could not read widget action queue: $e');
      return const [];
    }
  }

  static Future<void> _clear(int applied) async {
    try {
      final current = await _read();
      final rest = current.length > applied ? current.sublist(applied) : const <String>[];
      await HomeWidget.saveWidgetData<String>(
        _queueKey,
        rest.isEmpty ? '' : json.encode(rest),
      );
    } catch (e) {
      debugPrint('Could not clear widget action queue: $e');
    }
  }

  static DateTime? _dayOf(Uri uri) {
    final day = uri.queryParameters['day'];
    if (day != null && day.length == 10) {
      try {
        return parseDayKey(day);
      } catch (e) {
        return null;
      }
    }
    final index = int.tryParse(uri.queryParameters['dayIndex'] ?? '');
    if (index == null) return null;
    return AppClock.now().subtract(Duration(days: 6 - index)).atMidnight;
  }

  static String? _applyLink(Map<String, Habit> habits, Uri uri) {
    final habit = habits[uri.queryParameters['habit']];
    if (habit == null) return null;
    final completions = HabitLinks.apply(habit, uri);
    if (completions == null) return null;
    habits[habit.id] = habit.copyWith(completions: completions);
    return habit.id;
  }

  static String? _apply(Map<String, Habit> habits, Uri uri) {
    final habitId = uri.queryParameters['habitId'];
    if (habitId == null) return null;

    final habit = habits[habitId];
    if (habit == null) return null;

    final target = _dayOf(uri);
    if (target == null) return null;
    final delta = double.tryParse(uri.queryParameters['delta'] ?? '') ??
        habit.incrementAmount;

    final action = uri.queryParameters['action'] ?? 'toggle';
    if (action == 'toggle' && habit.needsFocusSession) return null;

    final completions = switch (action) {
      'relapse' => habit.completions.containsKey(target.dayKey)
          ? CompletionOps.clearRelapse(habit, target)
          : CompletionOps.logRelapse(habit, target),
      'progress' when habit.isScale => CompletionOps.addProgress(
          habit,
          target,
          _nextLevel(habit, target),
        ),
      'progress' => CompletionOps.addProgress(habit, target, delta),
      'scale' => CompletionOps.addProgress(
          habit,
          target,
          (int.tryParse(uri.queryParameters['level'] ?? '') ?? 0)
                  .clamp(0, 5) -
              (habit.completions[target.dayKey]?.count ?? 0),
        ),
      'step' => CompletionOps.setStep(
          habit, target, uri.queryParameters['step'] ?? '', true),
      _ => CompletionOps.toggle(habit, target),
    };

    habits[habitId] = habit.copyWith(completions: completions);
    return habitId;
  }

  static double _nextLevel(Habit habit, DateTime day) {
    final level = (habit.completions[day.dayKey]?.count ?? 0).round();
    return (level >= 5 ? 1 : level + 1) - level.toDouble();
  }
}
