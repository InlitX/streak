import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/utils/cover_storage.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/room/state/room_controller.dart';
import 'package:streak/services/backup_service.dart';
import 'package:streak/services/notification_service.dart';

class FolderSync {
  const FolderSync._();

  static const _prefix = 'streak_backup_';
  static const _seenKey = 'folderSeenAt';
  static const _seenByKey = 'folderSeenBy';

  static bool get isSet =>
      LocalStore.setting('autoBackupFolder', '').isNotEmpty;

  static final _peeked =
      <String, ({DateTime modified, DateTime? at, String device})>{};

  static Future<int> pull({Duration wait = const Duration(seconds: 20)}) async {
    final folder = LocalStore.setting('autoBackupFolder', '');
    if (folder.isEmpty) return 0;
    try {
      final since = DateTime.tryParse(LocalStore.setting(_seenKey, ''));
      final seen = {
        for (final MapEntry(:key, :value)
            in LocalStore.settingMap(_seenByKey).entries)
          if (DateTime.tryParse('$value') case final at?) key: at,
      };
      final batch = await incoming(Directory(folder), since, seen).timeout(wait);
      if (batch.isEmpty) return 0;
      return await LocalStore.guardWrites(() => _store(batch, since, seen));
    } catch (e) {
      debugPrint('Could not read the shared folder: $e');
      return 0;
    }
  }

  static Future<int> _store(
    List<BackupData> batch,
    DateTime? since,
    Map<String, DateTime> seen,
  ) async {
      var brought = 0;
      var latest = since;
      for (final data in batch) {
        brought += await _absorb(data);
        final at = data.exportedAt!;
        if (data.device.isEmpty) {
          if (latest == null || at.isAfter(latest)) latest = at;
        } else {
          final known = seen[data.device];
          if (known == null || at.isAfter(known)) seen[data.device] = at;
        }
      }
      if (latest != null && latest != since) {
        await LocalStore.writeSetting(_seenKey, latest.toIso8601String());
      }
      await LocalStore.writeSetting(_seenByKey, {
        for (final MapEntry(:key, :value) in seen.entries)
          key: value.toIso8601String(),
      });
      return brought;
  }

  static Future<List<BackupData>> incoming(
    Directory dir,
    DateTime? since, [
    Map<String, DateTime> seen = const {},
  ]) async {
    final self = LocalStore.deviceId;
    bool taken(DateTime? at, String device) {
      final mark = device.isEmpty ? since : seen[device];
      return at == null ||
          device == self ||
          (mark != null && !at.isAfter(mark));
    }

    final found = <BackupData>[];
    for (final file in await backupsIn(dir)) {
      final name = _name(file);
      if (name.endsWith('_$self.json')) continue;
      final DateTime modified;
      try {
        modified = await file.lastModified();
      } catch (_) {
        continue;
      }
      final peek = _peeked[file.path];
      if (peek != null &&
          peek.modified == modified &&
          taken(peek.at, peek.device)) {
        continue;
      }
      final BackupData data;
      try {
        data = BackupService.parse(await file.readAsString());
      } catch (e) {
        debugPrint('Skipping $name: $e');
        _peeked.remove(file.path);
        continue;
      }
      final empty = data.isEmpty && data.deleted.isEmpty;
      _peeked[file.path] = (
        modified: modified,
        at: empty ? null : data.exportedAt,
        device: data.device,
      );
      if (empty || taken(data.exportedAt, data.device)) continue;
      found.add(data);
    }
    return found..sort((a, b) => a.exportedAt!.compareTo(b.exportedAt!));
  }

  static Future<List<File>> backupsIn(Directory dir) async {
    if (!await dir.exists()) return const [];
    final entries = await dir.list().toList();
    return entries
        .whereType<File>()
        .where((f) => _name(f).startsWith(_prefix) && _name(f).endsWith('.json'))
        .toList()
      ..sort((a, b) => _name(b).compareTo(_name(a)));
  }

  static Future<int> _absorb(BackupData data) =>
      LocalStore.quietly(() => _take(data));

  static Future<int> _take(BackupData data) async {
    final stamps = data.changes;
    final home = (await appDataDir()).path;
    String here(String path) => CoverStorage.localize(path, home);
    List<String> allHere(List<String> paths) => [for (final path in paths) here(path)];
    var brought =
        LocalStore.setting('autoSync', false) ? await _forget(data.deleted) : 0;

    for (final sent in data.habits) {
      final id = sent.id;
      if (_buried(id, stamps[id])) continue;
      final theirs = sent.copyWith(
        coverPath: here(sent.coverPath),
        bookCoverPath: here(sent.bookCoverPath),
        iconPhoto: here(sent.iconPhoto),
      );
      final ours = LocalStore.habit(id);
      final newer = _theirsNewer(stamps[id], id);
      final ourCut = LocalStore.clearedAt(id);
      final theirCut = data.cleared[id];
      final cut = _later(ourCut, theirCut);
      final theirDays = _since(theirs.completions, cut, theirCut);
      final merged = ours == null
          ? theirs.copyWith(completions: theirDays)
          : (newer ? theirs : ours).copyWith(
              completions: _newestDays(
                id,
                _since(ours.completions, cut, ourCut),
                theirDays,
                data.days,
              ),
              missReasons: newer
                  ? {...ours.missReasons, ...theirs.missReasons}
                  : {...theirs.missReasons, ...ours.missReasons},
            );
      if (cut != null && cut != ourCut) {
        await LocalStore.stampCleared([id], cut);
      }
      if (ours != null && _same(ours.toMap(), merged.toMap())) continue;
      brought++;
      await LocalStore.writeHabit(merged);
      if (newer) await _adopt(id, stamps[id]);
    }
    if (LocalStore.setting('autoSync', false)) {
      await LocalStore.stampDays({
        for (final MapEntry(:key, :value) in data.days.entries)
          if (value > (LocalStore.days[key] ?? 0)) key: value,
      });
    }

    for (final category in data.categories) {
      final id = category.id;
      if (_buried(id, stamps[id])) continue;
      final mine = LocalStore.category(id);
      if (mine != null &&
          (!_theirsNewer(stamps[id], id) || _same(mine.toMap(), category.toMap()))) {
        continue;
      }
      if (!await LocalStore.mergeCategory(category)) continue;
      brought++;
      await _adopt(id, stamps[id]);
    }
    bool orphan(String habitId) =>
        LocalStore.habit(habitId) == null && LocalStore.deletedAt(habitId) != null;
    final notes = data.notes
        .where((n) => !orphan(n.habitId))
        .map((n) => n.copyWith(photos: allHere(n.photos)));
    final todos = data.todos
        .map((t) => t.copyWith(photos: allHere(t.photos), cover: here(t.cover)));
    brought += await _records(notes, stamps, (n) => n.id, LocalStore.note, (n) => n.toMap(), LocalStore.writeNote);
    brought += await _records(data.focus.where((f) => !orphan(f.habitId)), stamps,
        (f) => f.id, LocalStore.focusSession, (f) => f.toMap(), LocalStore.writeFocusSession);
    brought += await _records(todos, stamps, (t) => t.id,
        LocalStore.todo, (t) => t.toMap(), LocalStore.writeTodo);
    brought += await _records(data.todoTags, stamps, (t) => t.id,
        LocalStore.todoTag, (t) => t.toMap(), LocalStore.writeTodoTag);
    if (await mergeRoomPurchases(data.settings)) brought++;
    return brought;
  }

  static Future<int> _forget(Map<String, int> deleted) async {
    var brought = 0;
    for (final MapEntry(key: id, value: at) in deleted.entries) {
      final known = LocalStore.deletedAt(id);
      if (known != null && known >= at) continue;
      final edited = LocalStore.changedAt(id);
      if (edited != null && edited > at) continue;
      if (await _remove(id)) brought++;
      await LocalStore.stampDeleted(id, at);
    }
    return brought;
  }

  static Future<bool> _remove(String id) async {
    final notifications = NotificationService();
    if (LocalStore.habit(id) != null) {
      try {
        await notifications.cancelFor(id);
      } catch (e) {
        debugPrint('Could not cancel the reminders of $id: $e');
      }
      await LocalStore.removeHabit(id);
      await LocalStore.removeNotesFor(id);
      await LocalStore.removeFocusFor(id);
      return true;
    }
    if (LocalStore.todo(id) != null) {
      try {
        await notifications.cancelTodo(id);
      } catch (e) {
        debugPrint('Could not cancel the reminder of $id: $e');
      }
      await LocalStore.removeTodo(id);
      return true;
    }
    if (LocalStore.note(id) != null) {
      await LocalStore.removeNote(id);
      return true;
    }
    if (LocalStore.focusSession(id) != null) {
      await LocalStore.removeFocusSessions([id]);
      return true;
    }
    if (LocalStore.todoTag(id) != null) {
      await LocalStore.removeTodoTag(id);
      return true;
    }
    if (LocalStore.category(id) != null) {
      await LocalStore.removeCategory(id);
      return true;
    }
    return false;
  }

  static bool _buried(String id, int? theirs) {
    final gone = LocalStore.deletedAt(id);
    return gone != null && (theirs == null || theirs <= gone);
  }

  static Future<int> _records<T>(
    Iterable<T> items,
    Map<String, int> stamps,
    String Function(T) idOf,
    T? Function(String) ours,
    Map<String, dynamic> Function(T) mapOf,
    Future<void> Function(T) write,
  ) async {
    var brought = 0;
    for (final theirs in items) {
      final id = idOf(theirs);
      if (_buried(id, stamps[id])) continue;
      final mine = ours(id);
      if (mine != null &&
          (!_theirsNewer(stamps[id], id) || _same(mapOf(mine), mapOf(theirs)))) {
        continue;
      }
      brought++;
      await write(theirs);
      await _adopt(id, stamps[id]);
    }
    return brought;
  }

  static Map<String, Completion> _newestDays(
    String id,
    Map<String, Completion> ours,
    Map<String, Completion> theirs,
    Map<String, int> stamps,
  ) {
    final out = mergeCompletions(ours, theirs);
    if (!LocalStore.setting('autoSync', false)) return out;
    for (final day in {...ours.keys, ...theirs.keys}) {
      final mine = LocalStore.days['$id|$day'];
      final other = stamps['$id|$day'];
      if (mine == null && other == null) continue;
      final theirsWin = other != null && (mine == null || other > mine);
      final pick = theirsWin ? theirs[day] : ours[day];
      pick == null ? out.remove(day) : out[day] = pick;
    }
    return out;
  }

  static int? _later(int? a, int? b) =>
      a == null ? b : (b == null || a >= b ? a : b);

  static Map<String, Completion> _since(
    Map<String, Completion> days,
    int? cut,
    int? known,
  ) {
    if (cut == null || cut == known) return days;
    final end = DateTime.fromMillisecondsSinceEpoch(cut);
    final last = DateTime(end.year, end.month, end.day);
    return {
      for (final entry in days.entries)
        if (entry.value.day?.isAfter(last) ?? true) entry.key: entry.value,
    };
  }

  static bool _theirsNewer(int? theirs, String id) {
    final ours = LocalStore.changedAt(id);
    if (theirs == null) return ours == null;
    return ours == null || theirs > ours;
  }

  static Future<void> _adopt(String id, int? at) async {
    if (at != null) await LocalStore.stampChange(id, at);
  }

  static Map<String, Completion> mergeCompletions(
    Map<String, Completion> ours,
    Map<String, Completion> theirs,
  ) {
    final out = {...ours};
    for (final entry in theirs.entries) {
      final mine = out[entry.key];
      final other = entry.value;
      if (mine == null) {
        out[entry.key] = other;
        continue;
      }
      final kept = other.count > mine.count ||
              (other.count == mine.count &&
                  other.marks.length > mine.marks.length)
          ? other
          : mine;
      final spare = identical(kept, mine) ? other : mine;
      out[entry.key] = Completion(
        date: kept.date,
        count: kept.count,
        hour: kept.hour ?? spare.hour,
        minute: kept.hour != null ? kept.minute : spare.minute,
        marks: kept.marks,
        steps: {...mine.steps, ...other.steps},
        spent: kept.spent > 0 ? kept.spent : spare.spent,
      );
    }
    return out;
  }

  static bool _same(Map<String, dynamic> a, Map<String, dynamic> b) =>
      json.encode(a) == json.encode(b);

  static String _name(File file) => file.uri.pathSegments.last;
}
