import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/room/data/coin_ledger.dart';
import 'package:streak/features/room/data/room_catalog.dart';
import 'package:streak/features/room/data/room_goals.dart';
import 'package:streak/features/room/data/room_item.dart';
import 'package:streak/features/room/data/room_layout.dart';
import 'package:streak/features/room/widgets/room_painter.dart';
import 'package:streak/features/todos/data/todo.dart';

const int roomStylePrice = 150;

const String roomTrial = 'try';

const int roomStarterWall = 3;
const int roomStarterFloor = 1;
const String roomSyncKey = 'roomState';

List<RoomPlaced> roomStarter() => [
      RoomPlaced(uid: 'b1', id: 'bed_small_navy', u: 0, v: 6),
      RoomPlaced(uid: 'b2', id: 'desk_wood', u: 0, v: 17),
      RoomPlaced(uid: 'b3', id: 'chair_gray', look: 2, u: 0, v: 13),
      RoomPlaced(uid: 'b4', id: 'keyboard_dark', u: 1, v: 17),
      RoomPlaced(uid: 'b5', id: 'monitor_dark', u: 1, v: 19),
      RoomPlaced(uid: 'b6', id: 'tower_dark', u: 5, v: 17),
    ];

Map<String, int> _ownedCounts(Object? placed, Object? owned) {
  if (placed == null) {
    return {
      for (final item in roomStarter()) item.id: 1,
    };
  }
  return {
    if (owned is Map)
      for (final MapEntry(:key, :value) in owned.entries)
        if (key is String && value is int) key: value,
  };
}

Future<bool> mergeRoomPurchases(Map<String, Object?> theirs) async {
  if (theirs['roomPlaced'] == null && theirs['roomStyles'] == null) return false;
  final placed = LocalStore.setting<List<dynamic>?>('roomPlaced', null);
  final ours = _ownedCounts(placed, LocalStore.settingMap('roomOwned'));
  final other = _ownedCounts(theirs['roomPlaced'], theirs['roomOwned']);
  var price = 0;
  var changed = false;
  for (final MapEntry(key: id, value: count) in other.entries) {
    final item = roomItemById[id];
    final have = ours[id] ?? 0;
    if (item == null || count <= have) continue;
    price += item.price * (count - have);
    ours[id] = count;
    changed = true;
  }
  final starters = ['w$roomStarterWall', 'f$roomStarterFloor'];
  final styles = {
    ...LocalStore.setting<List<dynamic>>('roomStyles', starters).whereType<String>(),
  };
  for (final key in (theirs['roomStyles'] as List? ?? const []).whereType<String>()) {
    if (styles.add(key)) {
      price += roomStylePrice;
      changed = true;
    }
  }
  if (!changed) return false;
  if (placed == null) {
    await LocalStore.writeSetting('roomPlaced', [for (final item in roomStarter()) item.toJson()]);
  }
  await LocalStore.writeSetting('roomOwned', ours);
  await LocalStore.writeSetting('roomStyles', styles.toList());
  await LocalStore.writeSetting('roomSpent', LocalStore.setting('roomSpent', 0) + price);
  return true;
}

Future<bool> mergeRoomState(
  Map<String, Object?> theirs,
  Map<String, int> stamps,
) async {
  final theirAt = stamps[roomSyncKey];
  if (theirAt == null) return false;
  final ourAt = LocalStore.changedAt(roomSyncKey);
  if (ourAt != null && theirAt <= ourAt) return false;

  var changed = false;

  final theirPlaced = theirs['roomPlaced'];
  if (theirPlaced is List) {
    final oursPlaced = LocalStore.setting<List<dynamic>?>('roomPlaced', null);
    if (jsonEncode(oursPlaced) != jsonEncode(theirPlaced)) {
      await LocalStore.writeSetting('roomPlaced', theirPlaced);
      changed = true;
    }
  }

  for (final key in const ['roomWall', 'roomFloor', 'roomWeather']) {
    final value = theirs[key];
    if (value is! int) continue;
    final current = LocalStore.setting<int?>(key, null);
    if (current != value) {
      await LocalStore.writeSetting(key, value);
      changed = true;
    }
  }

  final theirSerial = theirs['roomSerial'];
  if (theirSerial is int) {
    final currentSerial = LocalStore.setting('roomSerial', 0);
    if (theirSerial > currentSerial) {
      await LocalStore.writeSetting('roomSerial', theirSerial);
      changed = true;
    }
  }

  await LocalStore.stampChange(roomSyncKey, theirAt);
  return changed;
}

List<RoomPlaced> roomShowcase() => [
      RoomPlaced(uid: 'h1', id: 'rug_olive', u: 1, v: 1),
      RoomPlaced(uid: 'h2', id: 'rug_moss', u: 16, v: 4),
      RoomPlaced(uid: 'h3', id: 'bed_green', u: 0, v: 6),
      RoomPlaced(uid: 'h4', id: 'nightstand', look: 1, u: 0, v: 2),
      RoomPlaced(uid: 'h5', id: 'lamp_desk_green', look: 1, u: 1, v: 3),
      RoomPlaced(uid: 'h6', id: 'sofa_gold', look: 1, u: 17, v: 6),
      RoomPlaced(uid: 'h7', id: 'table_dark', u: 22, v: 7),
      RoomPlaced(uid: 'h8', id: 'pouf_gold', u: 20, v: 14),
      RoomPlaced(uid: 'h9', id: 'wardrobe', u: 18, v: 19),
      RoomPlaced(uid: 'h10', id: 'drawers', u: 21, v: 19),
      RoomPlaced(uid: 'h11', id: 'photo_stand', u: 22, v: 19),
      RoomPlaced(uid: 'h12', id: 'dresser_tall', u: 29, v: 19),
      RoomPlaced(uid: 'h13', id: 'lamp_floor_cream', u: 26, v: 19),
      RoomPlaced(uid: 'h14', id: 'desk_hutch_green', u: 1, v: 17),
      RoomPlaced(uid: 'h15', id: 'chair_wood', look: 1, u: 3, v: 14),
      RoomPlaced(uid: 'h16', id: 'keyboard_dark', u: 4, v: 17),
      RoomPlaced(uid: 'h17', id: 'monitor_dark', u: 2, v: 19),
      RoomPlaced(uid: 'h18', id: 'tower_dark', u: 7, v: 17),
      RoomPlaced(uid: 'h19', id: 'bench_green', u: 8, v: 20),
      RoomPlaced(uid: 'h20', id: 'book_red', u: 13, v: 20),
      RoomPlaced(uid: 'h21', id: 'frame_night', look: 1, u: 0, v: 2, z: 37),
      RoomPlaced(uid: 'h22', id: 'frame_sunset', look: 1, u: 0, v: 6, z: 39),
      RoomPlaced(uid: 'h23', id: 'frame_oval', look: 1, u: 0, v: 12, z: 51),
      RoomPlaced(uid: 'h24', id: 'frame_field', look: 1, u: 0, v: 15, z: 38),
      RoomPlaced(uid: 'h25', id: 'frame_round_dark', u: 0, z: 41),
      RoomPlaced(uid: 'h26', id: 'frame_gold', u: 4, z: 41),
      RoomPlaced(uid: 'h27', id: 'clock_brown', u: 23, z: 43),
      RoomPlaced(uid: 'h28', id: 'frame_tree', u: 28, z: 38),
    ];

class RoomController extends ChangeNotifier {
  RoomController() {
    reload();
  }

  final List<RoomPlaced> _placed = [];
  final Map<String, int> _owned = {};
  final Set<String> _styles = {};
  int _spent = 0;
  int _wall = roomStarterWall;
  int _floor = roomStarterFloor;
  int _weather = 0;
  int _serial = 0;

  CoinLedger _ledger = CoinLedger.empty;
  Object? _habitsKey;
  int _focusKey = -1;

  void reload() {
    _placed.clear();
    _owned.clear();
    _styles.clear();
    final saved = LocalStore.setting<List<dynamic>?>('roomPlaced', null);
    if (saved == null) {
      _placed.addAll(roomStarter());
      for (final item in _placed) {
        _owned[item.id] = (_owned[item.id] ?? 0) + 1;
      }
    } else {
      for (final raw in saved.whereType<Map<dynamic, dynamic>>()) {
        final item = RoomPlaced.fromJson(raw);
        if (roomItemById.containsKey(item.id)) _placed.add(item);
      }
      final check = RoomLayout(List.of(_placed));
      _placed.removeWhere((p) => p.kind == RoomKind.cloth && !check.valid(p));
      final owned = LocalStore.settingMap('roomOwned');
      for (final entry in owned.entries) {
        if (entry.value is int) _owned[entry.key] = entry.value as int;
      }
    }
    _styles.addAll(
      LocalStore.setting<List<dynamic>>('roomStyles', const ['w$roomStarterWall', 'f$roomStarterFloor'])
          .whereType<String>(),
    );
    _spent = LocalStore.setting('roomSpent', 0);
    _wall = LocalStore.setting('roomWall', roomStarterWall);
    _floor = LocalStore.setting('roomFloor', roomStarterFloor);
    _weather = LocalStore.setting('roomWeather', 0);
    _serial = LocalStore.setting('roomSerial', 0);
    _habitsKey = null;
    _focusKey = -1;
    notifyListeners();
  }

  List<RoomPlaced> get placed => _placed;

  RoomLayout get layout => RoomLayout(_placed);

  int get wall => _wall;

  int get floor => _floor;

  int get weatherMode => _weather;

  bool get plainSky => _weather == 4;

  RoomWeather get weather {
    switch (_weather) {
      case 1:
        return RoomWeather.day;
      case 2:
        return RoomWeather.night;
      case 3:
        return RoomWeather.rain;
    }
    final hour = DateTime.now().hour;
    return hour >= 20 || hour < 7 ? RoomWeather.night : RoomWeather.day;
  }

  int owned(String id) => _owned[id] ?? 0;

  int placedCount(String id) => _placed.where((p) => p.id == id && p.uid != roomTrial).length;

  int stored(String id) => owned(id) - placedCount(id);

  int get storedTotal =>
      _owned.keys.fold(0, (sum, id) => sum + (stored(id) > 0 ? stored(id) : 0));

  bool ownsStyle(String key) => _styles.contains(key);

  CoinLedger ledgerFor(
    List<Habit> habits,
    List<FocusSession> sessions,
    List<Todo> todos,
    int doneTodos,
  ) {
    final key = sessions.fold(0, (sum, s) => sum + s.seconds) * 100000 +
        sessions.length * 1000 +
        doneTodos;
    if (identical(habits, _habitsKey) && key == _focusKey) return _ledger;
    _habitsKey = habits;
    _focusKey = key;
    _ledger = CoinLedger.of(habits, sessions, todos);
    return _ledger;
  }

  int balanceFrom(CoinLedger ledger) {
    final left = ledger.earned + roomGoalBonus(ledger) - _spent;
    return left < 0 ? 0 : left;
  }

  Future<RoomPlaced?> buy(RoomItem item) async {
    _owned[item.id] = owned(item.id) + 1;
    _spent += item.price;
    await LocalStore.writeSetting('roomSpent', _spent);
    return place(item.id);
  }

  Future<RoomPlaced?> place(String id) async {
    if (stored(id) <= 0) return null;
    final item = roomItemById[id]!;
    final fresh = RoomPlaced(uid: 'p${++_serial}', id: id);
    final spot = _spot(fresh, item);
    if (spot == null) {
      await save();
      return null;
    }
    _placed.add(spot);
    await save();
    return spot;
  }

  RoomPlaced? get trial {
    for (final item in _placed) {
      if (item.uid == roomTrial) return item;
    }
    return null;
  }

  RoomPlaced? preview(RoomItem item) {
    _placed.removeWhere((p) => p.uid == roomTrial);
    final spot = _spot(RoomPlaced(uid: roomTrial, id: item.id), item);
    if (spot == null) return null;
    _placed.add(spot);
    notifyListeners();
    return spot;
  }

  Future<RoomPlaced?> commitTrial(int balance) async {
    final probe = trial;
    if (probe == null) return null;
    final item = probe.item;
    if (balance < item.price) return null;
    final bought = RoomPlaced(
      uid: 'p${++_serial}',
      id: probe.id,
      look: probe.look,
      u: probe.u,
      v: probe.v,
      z: probe.z,
    );
    _placed[_placed.indexOf(probe)] = bought;
    _owned[item.id] = owned(item.id) + 1;
    _spent += item.price;
    await LocalStore.writeSetting('roomSpent', _spent);
    await save();
    return bought;
  }

  void dropTrial({bool quiet = false}) {
    final before = _placed.length;
    _placed.removeWhere((p) => p.uid == roomTrial);
    if (!quiet && _placed.length != before) notifyListeners();
  }

  List<(int, int, int, int)> _candidates(RoomItem item, int look, {bool? left}) {
    final out = <(int, int, int, int)>[];
    if (item.kind == RoomKind.curtain) return [(0, 8, 24, 0)];
    final sides = left == null ? [true, false] : [left];
    if (item.kind.onWall) {
      for (final side in sides) {
        final l = item.lookFor(left: side);
        if (item.looks[l].leftWall != side) continue;
        for (var z = 0; z <= 64; z++) {
          if (side) {
            for (var v = 0; v < 25; v++) {
              out.add((l, v >= rightWallV ? 8 : 0, v, z));
            }
          } else {
            for (var u = 0; u < 32; u++) {
              out.add((l, u, rightWallV, z));
            }
          }
        }
      }
      return out;
    }
    if (item.hugsWall) {
      for (final side in sides) {
        final l = item.lookFor(left: side);
        if (item.backLeft(l) != side) continue;
        final art = item.looks[l];
        if (side) {
          for (var v = 0; v + art.b <= rightWallV; v++) {
            out.add((l, 0, v, 0));
          }
        } else {
          for (var u = 0; u + art.a <= 32; u++) {
            out.add((l, u, rightWallV - art.b, 0));
          }
        }
      }
      return out;
    }
    for (var l = 0; l < item.looks.length; l++) {
      if (left != null && l != look) continue;
      for (var u = 0; u < 32; u++) {
        for (var v = 0; v < 24; v++) {
          out.add((l, u, v, 0));
        }
      }
    }
    return out;
  }

  RoomPlaced? _fit(
    RoomPlaced probe,
    Offset near, {
    bool? left,
    List<RoomPlaced>? others,
  }) {
    final item = probe.item;
    final trial = RoomLayout([...(others ?? _placed.where((p) => p != probe)), probe]);
    final keep = (probe.look, probe.u, probe.v, probe.z);
    final scored = <((int, int, int, int), double)>[];
    for (final c in _candidates(item, probe.look, left: left)) {
      probe
        ..look = c.$1
        ..u = c.$2
        ..v = c.$3
        ..z = c.$4;
      final box = probe.bounds(trial.hostOf(probe));
      var d = (box.center - near).distance;
      if (c.$1 != keep.$1) d += 0.5;
      if (item.kind.onWall) {
        for (final o in trial.items) {
          if (o.kind.isSolid && o.bounds(null).overlaps(box)) d += 400;
        }
        if (box.overlaps(curtainBox)) d += 400;
      }
      scored.add((c, d));
    }
    scored.sort((p, q) => p.$2.compareTo(q.$2));
    for (final (c, _) in scored) {
      probe
        ..look = c.$1
        ..u = c.$2
        ..v = c.$3
        ..z = c.$4;
      if (trial.valid(probe)) return probe;
    }
    probe
      ..look = keep.$1
      ..u = keep.$2
      ..v = keep.$3
      ..z = keep.$4;
    return null;
  }

  RoomPlaced? _spot(RoomPlaced fresh, RoomItem item) {
    final trial = RoomLayout([..._placed, fresh]);
    final homes = roomShowcase()
      ..sort((a, b) {
        final x = a.item.model == item.model ? 0 : 1;
        final y = b.item.model == item.model ? 0 : 1;
        return x.compareTo(y);
      });
    for (final home in homes) {
      final model = home.item;
      if (model.category != item.category || model.kind != item.kind) continue;
      fresh
        ..look = item.kind.onWall || item.hugsWall
            ? item.lookFor(left: model.kind.onWall ? home.leftWall : model.backLeft(home.look))
            : home.look % item.looks.length
        ..u = home.u
        ..v = home.v
        ..z = home.z;
      if (item.hugsWall && !item.backLeft(fresh.look)) {
        fresh.v = rightWallV - fresh.b;
      }
      if (!trial.valid(fresh)) continue;
      if (item.kind.onWall && _hidden(fresh)) continue;
      return fresh;
    }
    if (item.kind.isSmall) {
      for (final host in _placed) {
        if (host.kind != RoomKind.surface) continue;
        for (var u = host.u; u < host.u + host.a; u++) {
          for (var v = host.v + host.b - 1; v >= host.v; v--) {
            fresh
              ..look = 0
              ..u = u
              ..v = v;
            if (trial.valid(fresh)) return fresh;
          }
        }
      }
    }
    var near = item.kind.onWall ? const Offset(150, 40) : roomPoint(16, 9);
    for (final home in roomShowcase()) {
      if (home.item.category == item.category && home.kind == item.kind) {
        near = home.bounds(null).center;
        break;
      }
    }
    return _fit(fresh, near, others: _placed);
  }

  bool _hidden(RoomPlaced item) {
    final box = item.bounds(null);
    for (final o in _placed) {
      if (o != item && o.kind.isSolid && o.bounds(null).overlaps(box)) {
        return true;
      }
    }
    return false;
  }

  Future<bool> moveToWall(RoomPlaced item, {required bool left}) async {
    final near = item.bounds(layout.hostOf(item)).center;
    final done = _fit(item, near, left: left) != null;
    if (done) await save();
    return done;
  }

  Future<bool> nudge(RoomPlaced item) async {
    final near = item.bounds(layout.hostOf(item)).center;
    final done = _fit(item, near, left: item.kind.onWall || item.item.hugsWall
        ? (item.kind.onWall ? item.leftWall : item.item.backLeft(item.look))
        : false) != null;
    if (done) await save();
    return done;
  }

  Future<RoomPlaced?> swap(RoomPlaced old, RoomItem next, int balance) async {
    final free = stored(next.id) > 0;
    if (!free && balance < next.price) return null;
    final fresh = RoomPlaced(uid: 'p${_serial + 1}', id: next.id);
    final near = old.bounds(layout.hostOf(old)).center;
    final others = [for (final p in _placed) if (p != old) p];
    final bool? side = old.kind.onWall
        ? old.leftWall
        : (old.item.hugsWall && next.hugsWall ? old.item.backLeft(old.look) : null);
    fresh
      ..look = side == null ? old.look % next.looks.length : next.lookFor(left: side)
      ..u = old.u
      ..v = old.v
      ..z = old.z;
    final trial = RoomLayout([...others, fresh]);
    final placed = trial.valid(fresh)
        ? fresh
        : _fit(fresh, near, left: side, others: others);
    if (placed == null) return null;
    _serial++;
    if (!free) {
      _owned[next.id] = owned(next.id) + 1;
      _spent += next.price;
      await LocalStore.writeSetting('roomSpent', _spent);
    }
    final guests = layout.guestsOf(old);
    final index = _placed.indexOf(old);
    _placed[index] = placed;
    final now = layout;
    for (final guest in guests) {
      if (!now.valid(guest)) _placed.remove(guest);
    }
    await save();
    return placed;
  }

  List<RoomPlaced> snapshot() => [
        for (final item in _placed)
          if (item.uid != roomTrial) item.copy(),
      ];

  Future<void> restore(List<RoomPlaced> items) async {
    _placed
      ..clear()
      ..addAll([for (final item in items) item.copy()]);
    await save();
  }

  Future<void> setPhoto(RoomPlaced item, String path) async {
    item.photo = path;
    await save();
  }

  Future<void> carry(RoomPlaced host, RoomPlaced before, List<RoomPlaced> guests) async {
    if (guests.isEmpty) {
      await save();
      return;
    }
    final turned = before.a != host.a || before.b != host.b;
    final wasLeft = host.item.backLeft(before.look % host.item.looks.length);
    final nowLeft = host.item.backLeft(host.look % host.item.looks.length);
    for (final g in guests) {
      var fu = (g.u + g.a / 2 - before.u) / before.a;
      var fv = (g.v + g.b / 2 - before.v) / before.b;
      if (turned) {
        final ou = fu;
        if (nowLeft) {
          fu = 1 - fv;
          fv = ou;
        } else {
          fu = fv;
          fv = 1 - ou;
        }
      }
      if (wasLeft != nowLeft && g.kind != RoomKind.pet && g.item.looks.length > 1) {
        g.look = g.item.lookFor(left: nowLeft);
      }
      g
        ..u = (host.u + fu * host.a - g.a / 2).round().clamp(host.u, host.u + host.a - g.a)
        ..v = (host.v + fv * host.b - g.b / 2).round().clamp(host.v, host.v + host.b - g.b);
    }
    for (final g in guests) {
      if (layout.valid(g)) continue;
      final near = g.bounds(layout.hostOf(g)).center;
      if (_fit(g, near, left: false) == null) _placed.remove(g);
    }
    await save();
  }

  Future<void> putAway(RoomPlaced item) async {
    final guests = layout.guestsOf(item);
    _placed.remove(item);
    for (final guest in guests) {
      _placed.remove(guest);
    }
    await save();
  }

  Future<void> save() async {
    notifyListeners();
    await LocalStore.writeSetting(
      'roomPlaced',
      [
        for (final item in _placed)
          if (item.uid != roomTrial) item.toJson(),
      ],
    );
    await LocalStore.writeSetting('roomOwned', Map<String, int>.from(_owned));
    await LocalStore.writeSetting('roomSerial', _serial);
    await LocalStore.touchIds(const [roomSyncKey]);
  }

  Future<void> buyStyle(String key) async {
    if (_styles.contains(key)) return;
    _styles.add(key);
    _spent += roomStylePrice;
    await LocalStore.writeSetting('roomStyles', _styles.toList());
    await LocalStore.writeSetting('roomSpent', _spent);
    await useStyle(key);
  }

  Future<void> useStyle(String key) async {
    final index = int.parse(key.substring(1));
    if (key.startsWith('w')) {
      _wall = index.clamp(0, roomWalls - 1);
      await LocalStore.writeSetting('roomWall', _wall);
    } else {
      _floor = index.clamp(0, roomFloors - 1);
      await LocalStore.writeSetting('roomFloor', _floor);
    }
    notifyListeners();
    await LocalStore.touchIds(const [roomSyncKey]);
  }

  Future<void> cycleWeather() async {
    _weather = (_weather + 1) % 5;
    notifyListeners();
    await LocalStore.writeSetting('roomWeather', _weather);
    await LocalStore.touchIds(const [roomSyncKey]);
  }
}
