import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/services/backup_service.dart';
import 'package:streak/services/folder_sync.dart';
import 'package:streak/services/lan_sync.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  tearDown(() {
    LanSync.stop();
    LanSync.resetForTest();
  });

  test('lanSyncEnabled enables change and delete tracking without a folder', () async {
    await LocalStore.writeSetting('lanSyncEnabled', true);

    final habit = testHabit(id: 'read', name: 'Read', daysOld: 10);
    await LocalStore.writeHabit(habit);
    expect(LocalStore.changedAt('read'), isNotNull);

    await LocalStore.removeHabit('read');
    expect(LocalStore.deletedAt('read'), isNotNull);
  });

  test('FolderSync.absorb applies deletions when lanSyncEnabled is true', () async {
    await LocalStore.writeSetting('lanSyncEnabled', true);
    final habit = testHabit(id: 'run', name: 'Run', daysOld: 10);
    await LocalStore.writeHabit(habit);

    final data = BackupService.parseMapForSync({
      'app': 'streak',
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'device': 'other123',
      'habits': const <Object>[],
      'deleted': {
        'run': DateTime.now().millisecondsSinceEpoch + 1000,
      },
    });

    expect(data, isNotNull);
    final brought = await FolderSync.absorb(data!);
    expect(brought, 1);
    expect(LocalStore.habit('run'), isNull);
  });

  test('FolderSync.absorb unchecks a day when peer cleared it more recently', () async {
    await LocalStore.writeSetting('lanSyncEnabled', true);
    final day = AppClock.now().dayKey;
    final habit = testHabit(
      id: 'meditate',
      name: 'Meditate',
      daysOld: 10,
      done: [AppClock.now()],
    );
    await LocalStore.writeHabit(habit);

    final later = DateTime.now().millisecondsSinceEpoch + 5000;
    final cleared = habit.copyWith(completions: const <String, Completion>{});
    final data = BackupService.parseMapForSync({
      'app': 'streak',
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'device': 'other123',
      'habits': [cleared.toMap()],
      'changes': {'meditate': later},
      'days': {'meditate|$day': later},
    });

    expect(data, isNotNull);
    final brought = await FolderSync.absorb(data!);
    expect(brought, greaterThan(0));
    expect(LocalStore.habit('meditate')?.completions, isEmpty);
  });

  test('parseMapForSync returns null for empty payloads', () {
    final parsed = BackupService.parseMapForSync({
      'app': 'streak',
      'version': 2,
      'habits': const <Object>[],
    });
    expect(parsed, isNull);
  });

  test('LanSync generates a sync code and validates manual peer addresses', () async {
    expect(LanSync.syncKey, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}$')));
    expect(await LanSync.addManualPeer(''), isFalse);
    expect(await LanSync.addManualPeer('192.168.1.42:99999'), isFalse);
    expect(await LanSync.addManualPeer('192.168.1.42'), isTrue);
    expect(LanSync.peers.map((p) => p.address), contains('192.168.1.42:45455'));

    await LanSync.removePeer(LanSync.peers.first);
    expect(LanSync.peers, isEmpty);
  });
}
