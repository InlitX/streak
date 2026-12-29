import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/habits/data/habit.dart';

import 'support/app_harness.dart';

Habit _habit(String id, String name) => Habit(
      id: id,
      name: name,
      color: Colors.teal,
      order: 0,
      createdAt: DateTime(2026, 1, 1),
    );

Future<void> _changeFile(String box) async {
  final file = File(Hive.box(box).path!);
  await file.setLastModified(DateTime.now().add(const Duration(minutes: 1)));
}

void main() {
  useEmptyStore();

  test('a habit written while the store reopens is neither lost nor hidden', () async {
    await LocalStore.writeHabit(_habit('a', 'Read'));
    final reopening = LocalStore.reloadHabits();
    final writing = LocalStore.writeHabit(_habit('a', 'Read more'));
    await reopening;
    expect(LocalStore.readHabits()['a']!.name, 'Read more');
    await writing;
    await LocalStore.reloadHabits();
    expect(LocalStore.readHabits()['a']!.name, 'Read more');
  });

  test('a to-do written while the store reopens is neither lost nor hidden', () async {
    await LocalStore.writeTodo(testTodo(id: 't', text: 'Call'));
    final reopening = LocalStore.reloadTodos();
    final writing = LocalStore.writeTodo(testTodo(id: 't', text: 'Call', done: true));
    await reopening;
    expect(LocalStore.readTodos().single.done, isTrue);
    await writing;
    await LocalStore.reloadTodos();
    expect(LocalStore.readTodos().single.done, isTrue);
  });

  test('its own writes never look like a change from outside', () async {
    await LocalStore.writeHabit(_habit('a', 'Read'));
    await LocalStore.writeHabit(_habit('b', 'Run'));
    await LocalStore.removeHabit('a');
    expect(LocalStore.habitsChangedElsewhere, isFalse);

    await LocalStore.writeTodos([
      testTodo(id: 't', text: 'Call'),
      testTodo(id: 'u', text: 'Pay'),
      testTodo(id: 'v', text: 'Cook'),
    ]);
    await LocalStore.removeTodo('t');
    await LocalStore.removeTodos(['u']);
    expect(LocalStore.todosChangedElsewhere, isFalse);
  });

  test('a write here does not hide a change made outside', () async {
    await LocalStore.writeHabit(_habit('a', 'Read'));
    await LocalStore.writeTodo(testTodo(id: 't', text: 'Call'));
    await _changeFile('habits');
    await _changeFile('todos');
    await LocalStore.writeHabit(_habit('b', 'Run'));
    await LocalStore.writeTodo(testTodo(id: 'u', text: 'Pay'));
    expect(LocalStore.habitsChangedElsewhere, isTrue);
    expect(LocalStore.todosChangedElsewhere, isTrue);
  });
}
