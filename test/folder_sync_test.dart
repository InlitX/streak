import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/features/habits/data/category.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/room/data/room_layout.dart';
import 'package:streak/features/room/state/room_controller.dart';
import 'package:streak/features/todos/data/todo.dart';
import 'package:streak/services/folder_sync.dart';

import 'support/app_harness.dart';

final _monday = DateTime(2026, 3, 2);
final _tuesday = DateTime(2026, 3, 3);

Habit _run({List<DateTime> done = const []}) => testHabit(
      id: 'run',
      name: 'Run',
      done: done,
      daysOld: 400,
    );

Future<Directory> _folder() async {
  final dir = await Directory.systemTemp.createTemp('streak_sync');
  addTearDown(() => dir.deleteSync(recursive: true));
  await LocalStore.writeSetting('autoBackupFolder', dir.path);
  return dir;
}

Future<void> _drop(
  Directory dir,
  List<Habit> habits, {
  required DateTime at,
  String stamp = '2026-03-03_10-00-00',
  List<Todo> todos = const [],
  Map<String, int>? changes,
  Map<String, int>? deleted,
  Map<String, int>? cleared,
  Map<String, int>? days,
  String device = '',
  Map<String, Object?>? settings,
  List<Category> categories = const [],
}) async {
  final payload = {
    'app': 'streak',
    'version': 1,
    'exportedAt': at.toIso8601String(),
    if (device.isNotEmpty) 'device': device,
    'changes': ?changes,
    'deleted': ?deleted,
    'cleared': ?cleared,
    'days': ?days,
    'habits': habits.map((h) => h.toMap()).toList(),
    'todos': todos.map((t) => t.toMap()).toList(),
    'categories': categories.map((c) => c.toMap()).toList(),
    'settings': ?settings,
  };
  final suffix = device.isEmpty ? '' : '_$device';
  File('${dir.path}/streak_backup_$stamp$suffix.json')
      .writeAsStringSync(json.encode(payload));
}

int _ago(Duration offset) =>
    DateTime.now().subtract(offset).millisecondsSinceEpoch;

Future<Directory> _syncing() async {
  final dir = await _folder();
  await LocalStore.writeSetting('autoSync', true);
  return dir;
}

void main() {
  useEmptyStore();

  group('merging days', () {
    test('a day only the other device has is brought in', () {
      final merged = FolderSync.mergeCompletions(
        {'02-03-2026': const Completion(date: '02-03-2026')},
        {'03-03-2026': const Completion(date: '03-03-2026')},
      );
      expect(merged.keys, containsAll(['02-03-2026', '03-03-2026']));
    });

    test('a day only this device has is never dropped', () {
      final merged = FolderSync.mergeCompletions(
        {'02-03-2026': const Completion(date: '02-03-2026')},
        const {},
      );
      expect(merged.keys, contains('02-03-2026'));
    });

    test('when both logged the same day the bigger amount wins', () {
      final merged = FolderSync.mergeCompletions(
        {'02-03-2026': const Completion(date: '02-03-2026', count: 20)},
        {'02-03-2026': const Completion(date: '02-03-2026', count: 8)},
      );
      expect(merged['02-03-2026']!.count, 20);
    });

    test('checklist steps from both sides are kept', () {
      final merged = FolderSync.mergeCompletions(
        {
          '02-03-2026': const Completion(date: '02-03-2026', steps: {'s1'}),
        },
        {
          '02-03-2026': const Completion(date: '02-03-2026', steps: {'s2'}),
        },
      );
      expect(merged['02-03-2026']!.steps, {'s1', 's2'});
    });

    test('the times of each check survive the merge', () {
      final merged = FolderSync.mergeCompletions(
        {
          '02-03-2026': const Completion(
            date: '02-03-2026',
            count: 2,
            hour: 9,
            minute: 30,
            marks: [570, 1200],
          ),
        },
        {'02-03-2026': const Completion(date: '02-03-2026', hour: 8)},
      );
      final day = merged['02-03-2026']!;
      expect(day.count, 2);
      expect(day.minute, 30);
      expect(day.marks, [570, 1200]);
    });
  });

  group('reading the folder', () {
    test('nothing older than what we already took is read again', () async {
      final dir = await _folder();
      await _drop(dir, [_run()], at: DateTime(2026, 3, 3, 10));

      expect(await FolderSync.incoming(dir, DateTime(2026, 3, 4)), isEmpty);
      expect(await FolderSync.incoming(dir, DateTime(2026, 3, 2)), hasLength(1));
    });

    test('a broken file does not stop the older good one', () async {
      final dir = await _folder();
      await _drop(dir, [_run()],
          at: DateTime(2026, 3, 3, 10), stamp: '2026-03-03_10-00-00');
      File('${dir.path}/streak_backup_2026-03-04_10-00-00.json')
          .writeAsStringSync('{ this is not json');

      final data = await FolderSync.incoming(dir, null);
      expect(data, hasLength(1));
      expect(data.single.habits.single.id, 'run');
    });

    test('a file that could not be read is tried again, even unchanged', () async {
      final dir = await _folder();
      await _drop(dir, [_run()],
          at: DateTime(2026, 3, 3, 10), stamp: '2026-03-03_10-00-00');
      final file = File('${dir.path}/streak_backup_2026-03-03_10-00-00.json');
      final good = file.readAsStringSync();
      final modified = file.lastModifiedSync();

      file.writeAsStringSync('{ half downloaded');
      file.setLastModifiedSync(modified);
      expect(await FolderSync.incoming(dir, null), isEmpty);

      file.writeAsStringSync(good);
      file.setLastModifiedSync(modified);
      expect(await FolderSync.incoming(dir, null), hasLength(1));
    });

    test('an empty folder is simply nothing to do', () async {
      final dir = await _folder();
      expect(await FolderSync.incoming(dir, null), isEmpty);
      expect(await FolderSync.pull(), 0);
    });
  });

  group('pulling', () {
    test('the other device\'s day arrives and ours stays', () async {
      final dir = await _folder();
      await LocalStore.writeHabit(_run(done: [_tuesday]));
      await _drop(dir, [_run(done: [_monday])], at: DateTime(2026, 3, 3, 10));

      expect(await FolderSync.pull(), 1);

      final after = LocalStore.readHabits()['run']!;
      expect(after.completions.keys, containsAll([
        _monday.dayKey,
        _tuesday.dayKey,
      ]));
    });

    test('a habit only this device has is left alone', () async {
      final dir = await _folder();
      await LocalStore.writeHabit(_run(done: [_tuesday]));
      await LocalStore.writeHabit(testHabit(id: 'mine', name: 'Only here'));
      await _drop(dir, [_run(done: [_monday])], at: DateTime(2026, 3, 3, 10));

      await FolderSync.pull();

      expect(LocalStore.readHabits()['mine'], isNotNull);
      expect(LocalStore.readHabits()['mine']!.name, 'Only here');
    });

    test('a habit only the other device has is created here', () async {
      final dir = await _folder();
      await _drop(
        dir,
        [testHabit(id: 'theirs', name: 'From the tablet')],
        at: DateTime(2026, 3, 3, 10),
      );

      expect(await FolderSync.pull(), 1);
      expect(LocalStore.readHabits()['theirs']!.name, 'From the tablet');
    });

    test('pulling twice does not do the work twice', () async {
      final dir = await _folder();
      await LocalStore.writeHabit(_run(done: [_tuesday]));
      await _drop(dir, [_run(done: [_monday])], at: DateTime(2026, 3, 3, 10));

      expect(await FolderSync.pull(), 1);
      expect(await FolderSync.pull(), 0);
    });

    test('an unchanged habit is not counted as a change', () async {
      final dir = await _folder();
      final habit = _run(done: [_monday]);
      await LocalStore.writeHabit(habit);
      await _drop(dir, [habit], at: DateTime(2026, 3, 3, 10));

      expect(await FolderSync.pull(), 0);
    });

    test('with no folder set it does nothing at all', () async {
      await LocalStore.writeSetting('autoBackupFolder', '');
      await LocalStore.writeHabit(_run(done: [_tuesday]));

      expect(await FolderSync.pull(), 0);
      expect(LocalStore.readHabits()['run']!.completions, hasLength(1));
    });
  });

  group('the newest change wins', () {
    test('a rename here is not undone by an older copy from the other device', () async {
      final dir = await _folder();
      await LocalStore.writeHabit(_run(done: [_tuesday]));
      await _drop(
        dir,
        [testHabit(id: 'run', name: 'Old name', done: [_monday], daysOld: 400)],
        at: DateTime(2026, 3, 3, 10),
        changes: {'run': _ago(const Duration(hours: 1))},
        device: 'phone',
      );

      await FolderSync.pull();

      final after = LocalStore.readHabits()['run']!;
      expect(after.name, 'Run');
      expect(after.completions.keys, containsAll([_monday.dayKey, _tuesday.dayKey]));
    });

    test('a newer rename from the other device arrives', () async {
      final dir = await _folder();
      await LocalStore.writeHabit(_run());
      await _drop(
        dir,
        [testHabit(id: 'run', name: 'Morning run', daysOld: 400)],
        at: DateTime(2026, 3, 3, 10),
        changes: {'run': _ago(const Duration(hours: -1))},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.name, 'Morning run');
    });

    test('a to-do finished here is not reopened by an older copy', () async {
      final dir = await _folder();
      final made = DateTime(2026, 3, 1);
      await LocalStore.writeTodo(
        testTodo(id: 'milk', text: 'Buy milk', done: true, createdAt: made),
      );
      await _drop(
        dir,
        const [],
        todos: [testTodo(id: 'milk', text: 'Buy milk', createdAt: made)],
        at: DateTime(2026, 3, 3, 10),
        changes: {'milk': _ago(const Duration(hours: 1))},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.todo('milk')!.done, isTrue);
    });
  });

  group('several copies', () {
    test('every new copy from the other device is read, not only the last', () async {
      final dir = await _folder();
      await _drop(
        dir,
        [testHabit(id: 'read', name: 'Read')],
        at: DateTime(2026, 3, 3, 9),
        stamp: '2026-03-03_09-00-00',
        device: 'phone',
      );
      await _drop(
        dir,
        [testHabit(id: 'walk', name: 'Walk')],
        at: DateTime(2026, 3, 3, 10),
        stamp: '2026-03-03_10-00-00',
        device: 'phone',
      );

      expect(await FolderSync.pull(), 2);

      expect(LocalStore.readHabits().keys, containsAll(['read', 'walk']));
    });

    test('copies written by this device are skipped', () async {
      final dir = await _folder();
      await _drop(
        dir,
        [testHabit(id: 'ghost', name: 'Deleted here')],
        at: DateTime(2026, 3, 3, 10),
        device: LocalStore.deviceId,
      );

      expect(await FolderSync.pull(), 0);
      expect(LocalStore.readHabits()['ghost'], isNull);
    });
  });

  group('room', () {
    test('things bought on the other device arrive and are paid once', () async {
      final dir = await _folder();
      final sofa = roomItemById['sofa_gold']!;
      final starters = {for (final item in roomStarter()) item.id: 1};
      await _drop(dir, [_run()], at: DateTime(2026, 3, 3, 10), settings: {
        'roomPlaced': const [],
        'roomOwned': {...starters, sofa.id: 1},
        'roomStyles': ['w$roomStarterWall', 'f$roomStarterFloor', 'w5'],
        'roomSpent': sofa.price + roomStylePrice,
      });

      expect(await FolderSync.pull(), 2);
      final owned = LocalStore.settingMap('roomOwned');
      expect(owned[sofa.id], 1);
      expect(owned['bed_small_navy'], 1);
      expect(LocalStore.setting<List<dynamic>>('roomStyles', const []), contains('w5'));
      expect(LocalStore.setting('roomSpent', 0), sofa.price + roomStylePrice);
      expect(RoomController().stored(sofa.id), 1);
      expect(await FolderSync.pull(), 0);
    });
  });

  group('deleting', () {
    test('a habit deleted on the other device is deleted here', () async {
      final dir = await _syncing();
      await LocalStore.quietly(() => LocalStore.writeHabit(_run(done: [_monday])));
      await _drop(
        dir,
        [testHabit(id: 'walk', name: 'Walk')],
        at: DateTime(2026, 3, 3, 10),
        deleted: {'run': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits().keys, ['walk']);
    });

    test('a habit edited here after the other device deleted it stays', () async {
      final dir = await _syncing();
      await _drop(
        dir,
        [testHabit(id: 'walk', name: 'Walk')],
        at: DateTime(2026, 3, 3, 10),
        deleted: {'run': _ago(const Duration(hours: 1))},
        device: 'phone',
      );
      await LocalStore.writeHabit(_run(done: [_monday]));

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run'], isNotNull);
    });

    test('with keep in sync off nothing is deleted', () async {
      final dir = await _folder();
      await LocalStore.quietly(() => LocalStore.writeHabit(_run(done: [_monday])));
      await _drop(
        dir,
        [testHabit(id: 'walk', name: 'Walk')],
        at: DateTime(2026, 3, 3, 10),
        deleted: {'run': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run'], isNotNull);
    });

    test('something deleted here is not brought back by an older copy', () async {
      final dir = await _syncing();
      await LocalStore.writeHabit(_run());
      await LocalStore.removeHabit('run');
      await _drop(
        dir,
        [_run(done: [_monday])],
        at: DateTime(2026, 3, 3, 10),
        changes: {'run': _ago(const Duration(hours: 1))},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run'], isNull);
    });

    test('with keep in sync off something deleted here stays deleted', () async {
      final dir = await _folder();
      await LocalStore.writeHabit(_run());
      await LocalStore.removeHabit('run');
      await _drop(
        dir,
        [_run(done: [_monday])],
        at: DateTime(2026, 3, 3, 10),
        changes: {'run': _ago(const Duration(hours: 1))},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run'], isNull);
    });

    test('a copy from an older version does not bring it back either', () async {
      final dir = await _syncing();
      await LocalStore.writeHabit(_run());
      await LocalStore.removeHabit('run');
      await _drop(dir, [_run(done: [_monday])], at: DateTime(2026, 3, 3, 10));

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run'], isNull);
    });

    test('something deleted here comes back if the other device edited it later', () async {
      final dir = await _syncing();
      await LocalStore.writeHabit(_run());
      await LocalStore.removeHabit('run');
      await _drop(
        dir,
        [testHabit(id: 'run', name: 'Morning run', daysOld: 400)],
        at: DateTime(2026, 3, 3, 10),
        changes: {'run': _ago(const Duration(hours: -1))},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.name, 'Morning run');
      expect(LocalStore.deletedAt('run'), isNull);
    });

    test('deleting is written down and creating it again forgets that', () async {
      await _folder();
      await LocalStore.writeHabit(_run());
      await LocalStore.removeHabit('run');
      expect(LocalStore.deletedAt('run'), isNotNull);
      expect(LocalStore.changedAt('run'), isNull);

      await LocalStore.writeHabit(_run());
      expect(LocalStore.deletedAt('run'), isNull);
    });

    test('a to-do deleted on the other device is deleted here', () async {
      final dir = await _syncing();
      await LocalStore.quietly(() => LocalStore.writeTodo(testTodo(id: 'milk', text: 'Buy milk')));
      await _drop(
        dir,
        [testHabit(id: 'walk', name: 'Walk')],
        at: DateTime(2026, 3, 3, 10),
        deleted: {'milk': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.todo('milk'), isNull);
    });

    test('a copy where everything was deleted still deletes it here', () async {
      final dir = await _syncing();
      await LocalStore.quietly(() => LocalStore.writeHabit(_run()));
      await _drop(
        dir,
        const [],
        at: DateTime(2026, 3, 3, 10),
        deleted: {'run': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits(), isEmpty);
    });
  });

  group('more than two devices', () {
    test('a copy that arrives late from a third device is still read', () async {
      final dir = await _folder();
      await _drop(dir, [testHabit(id: 'walk', name: 'Walk')],
          at: DateTime(2026, 3, 3, 10, 5),
          stamp: '2026-03-03_10-05-00',
          device: 'tablet');
      expect(await FolderSync.pull(), 1);

      await _drop(dir, [testHabit(id: 'read', name: 'Read')],
          at: DateTime(2026, 3, 3, 10, 3),
          stamp: '2026-03-03_10-03-00',
          device: 'laptop');
      expect(await FolderSync.pull(), 1);

      expect(LocalStore.readHabits().keys, containsAll(['walk', 'read']));
    });
  });

  group('missed day reasons', () {
    test('a newer reason from the other device replaces ours', () async {
      final dir = await _syncing();
      await LocalStore.quietly(() => LocalStore.writeHabit(
            _run().copyWith(missReasons: {_monday.dayKey: 'sick'}),
          ));
      await _drop(
        dir,
        [_run().copyWith(missReasons: {_monday.dayKey: 'travelling'})],
        at: DateTime(2026, 3, 3, 10),
        changes: {'run': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.missReasons[_monday.dayKey],
          'travelling');
    });
  });

  group('clearing progress', () {
    test('days the other device still has do not come back', () async {
      final dir = await _syncing();
      await LocalStore.writeHabit(_run(done: [_monday, _tuesday]));
      await LocalStore.clearProgress();
      await _drop(
        dir,
        [_run(done: [_monday, _tuesday])],
        at: DateTime(2026, 3, 3, 10),
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.completions, isEmpty);
    });

    test('a clear made on the other device clears here too', () async {
      final dir = await _syncing();
      await LocalStore.quietly(
        () => LocalStore.writeHabit(_run(done: [_monday, _tuesday])),
      );
      await _drop(
        dir,
        [_run()],
        at: DateTime(2026, 3, 3, 10),
        cleared: {'run': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.completions, isEmpty);
      expect(LocalStore.clearedAt('run'), isNotNull);
    });
  });
  group('unchecking travels', () {
    Habit steps(Set<String> done) => _run().copyWith(
          completions: {
            _monday.dayKey: Completion(date: _monday.dayKey, steps: done),
          },
        );

    test('a step unchecked on the other device is unchecked here', () async {
      final dir = await _syncing();
      await LocalStore.quietly(() => LocalStore.writeHabit(steps({'s1', 's2'})));
      await _drop(
        dir,
        [steps({'s1'})],
        at: DateTime(2026, 3, 3, 10),
        days: {'run|${_monday.dayKey}': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.completions[_monday.dayKey]!.steps, {'s1'});
    });

    test('a day unchecked on the other device is unchecked here', () async {
      final dir = await _syncing();
      await LocalStore.quietly(() => LocalStore.writeHabit(_run(done: [_monday, _tuesday])));
      await _drop(
        dir,
        [_run(done: [_tuesday])],
        at: DateTime(2026, 3, 3, 10),
        days: {'run|${_monday.dayKey}': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.completions.keys, [_tuesday.dayKey]);
    });

    test('a step checked here after the other device unchecked it stays', () async {
      final dir = await _syncing();
      await LocalStore.writeHabit(steps({'s1', 's2'}));
      await _drop(
        dir,
        [steps({'s1'})],
        at: DateTime(2026, 3, 3, 10),
        days: {'run|${_monday.dayKey}': _ago(const Duration(hours: 1))},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.completions[_monday.dayKey]!.steps, {'s1', 's2'});
    });

    test('a copy without day marks still only adds days', () async {
      final dir = await _syncing();
      await LocalStore.quietly(() => LocalStore.writeHabit(_run(done: [_monday])));
      await _drop(dir, [_run(done: [_tuesday])], at: DateTime(2026, 3, 3, 10), device: 'phone');

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.completions.keys,
          containsAll([_monday.dayKey, _tuesday.dayKey]));
    });

    test('with keep in sync off an uncheck does not travel', () async {
      final dir = await _folder();
      await LocalStore.quietly(() => LocalStore.writeHabit(_run(done: [_monday])));
      await _drop(
        dir,
        [_run()],
        at: DateTime(2026, 3, 3, 10),
        days: {'run|${_monday.dayKey}': _ago(Duration.zero)},
        device: 'phone',
      );

      await FolderSync.pull();

      expect(LocalStore.readHabits()['run']!.completions.keys, [_monday.dayKey]);
    });

    test('unchecking here marks that day', () async {
      await _folder();
      await LocalStore.quietly(() => LocalStore.writeHabit(_run(done: [_monday])));
      await LocalStore.writeHabit(_run());

      expect(LocalStore.days.keys, ['run|${_monday.dayKey}']);
    });
  });
  group('categories and photos', () {
    Category category(String name) =>
        Category(id: 'c1', name: name, color: const Color(0xFF34C759));

    test('a category renamed here is not undone by the other device', () async {
      final dir = await _folder();
      await LocalStore.quietly(() => LocalStore.writeCategory(category('Work')));
      await LocalStore.writeCategory(category('Job'));
      await _drop(dir, [_run()],
          at: DateTime(2026, 3, 3, 10), device: 'phone', categories: [category('Work')]);

      await FolderSync.pull();

      expect(LocalStore.readCategories().map((c) => c.name), ['Job']);
    });

    test('a category deleted here does not come back', () async {
      final dir = await _folder();
      await LocalStore.writeCategory(category('Work'));
      await LocalStore.removeCategory('c1');
      await _drop(dir, [_run()],
          at: DateTime(2026, 3, 3, 10), device: 'phone', categories: [category('Work')]);

      await FolderSync.pull();

      expect(LocalStore.readCategories(), isEmpty);
    });

    test('a to-do edited on the other device keeps the photo stored here', () async {
      final dir = await _folder();
      final photo = File('${(await appDataDir()).path}/todos/1.jpg')
        ..createSync(recursive: true);
      final todo = testTodo(id: 't', text: 'Buy').copyWith(photos: [photo.path]);
      await LocalStore.quietly(() => LocalStore.writeTodo(todo));
      await _drop(
        dir,
        [_run()],
        at: DateTime(2026, 3, 3, 10),
        device: 'pc',
        todos: [
          todo.copyWith(text: 'Buy milk', photos: [r'C:\Streak/todos/1.jpg']),
        ],
        changes: {'t': _ago(Duration.zero)},
      );

      await FolderSync.pull();

      expect(LocalStore.todo('t')!.text, 'Buy milk');
      expect(LocalStore.todo('t')!.photos, [photo.path]);
    });
  });
}
