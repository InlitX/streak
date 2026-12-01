import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/features/room/data/room_art.dart';
import 'package:streak/features/room/data/room_catalog.dart';
import 'package:streak/features/room/data/room_item.dart';
import 'package:streak/features/room/data/room_layout.dart';
import 'package:streak/features/room/state/room_controller.dart';

import 'package:streak/core/database/local_store.dart';

import 'support/app_harness.dart';

Future<void> _art(WidgetTester tester) => tester.runAsync(() => RoomArt.loadAll([
      for (final item in roomItems)
        for (final look in item.looks) look.path,
    ]));

void main() {
  useEmptyStore();

  testWidgets('the artist rooms follow every rule', (tester) async {
    await _art(tester);
    for (final list in [roomStarter(), roomShowcase()]) {
      final layout = RoomLayout(list);
      for (final item in list) {
        expect(layout.problem(item), RoomProblem.none, reason: item.id);
      }
    }
  });

  testWidgets('every item bought lands in a valid spot', (tester) async {
    await _art(tester);
    final starter = {for (final p in roomStarter()) p.id};
    for (final item in roomItems) {
      if (starter.contains(item.id)) continue;
      await tester.runAsync(() async {
        await LocalStore.writeSetting('roomPlaced', [
          for (final p in roomStarter()) p.toJson(),
          if (item.kind == RoomKind.cloth) RoomPlaced(uid: 't', id: item.clothFor == 'table' ? 'table_dark' : 'side_dark', u: 20, v: 8).toJson(),
        ]);
        await LocalStore.writeSetting('roomOwned', <String, int>{});
      });
      final room = RoomController();
      final placed = await tester.runAsync(() => room.buy(item));
      expect(placed, isNotNull, reason: item.id);
if (placed == null) continue;
      final layout = room.layout;
      for (final p in room.placed) {
        expect(layout.problem(p), RoomProblem.none, reason: '${item.id} -> ${p.id}');
      }
      if (item.hugsWall) {
        final left = item.backLeft(placed.look);
        expect(left ? placed.u == 0 : placed.v + placed.b == rightWallV, isTrue, reason: item.id);
      }
    }
  });

  testWidgets('wall items never hang off the wall', (tester) async {
    await _art(tester);
    final clock = RoomPlaced(uid: 'c', id: 'clock_brown');
    final layout = RoomLayout([clock]);
    var ok = 0;
    for (var u = -4; u < 36; u++) {
      for (var z = -10; z < 80; z += 3) {
        clock
          ..u = u
          ..z = z;
        if (!layout.valid(clock)) continue;
        ok++;
        final box = clock.bounds(null);
        final plane = layout.planeOf(clock)!;
        expect(box.left >= plane.from && box.right <= plane.to + 1, isTrue);
        expect(box.overlaps(const Rect.fromLTWH(192, 0, 24, 120)), isFalse);
      }
    }
    expect(ok, greaterThan(20));
  });

  testWidgets('curtains and the window seat exclude each other', (tester) async {
    await _art(tester);
    final bench = RoomPlaced(uid: 'b', id: 'bench_green', u: 8, v: 20);
    final curtain = RoomPlaced(uid: 'c', id: 'curtains_wine', u: 8, v: 24);
    expect(RoomLayout([bench]).valid(bench), isTrue);
    expect(RoomLayout([bench, curtain]).valid(curtain), isFalse);
    expect(RoomLayout([curtain]).valid(curtain), isTrue);
  });

  testWidgets('swapping a bed keeps it against the same wall', (tester) async {
    await _art(tester);
    final room = RoomController();
    final bed = room.placed.firstWhere((p) => p.id == 'bed_small_navy');
    final next = await tester.runAsync(() => room.swap(bed, roomItems.firstWhere((i) => i.id == 'bed_rose'), 9999));
    expect(next, isNotNull);
    expect(next!.u, 0);
    expect(room.layout.valid(next), isTrue);
  });

  testWidgets('tablecloths only sit on their own table', (tester) async {
    await _art(tester);
    final table = RoomPlaced(uid: 't', id: 'table_wood', u: 20, v: 8);
    final side = RoomPlaced(uid: 's', id: 'side_pink', u: 10, v: 4);
    final big = RoomPlaced(uid: 'c', id: 'rug_gray', u: 20, v: 8);
    final small = RoomPlaced(uid: 'm', id: 'rug_gray_small', u: 10, v: 4);
    final plant = RoomPlaced(uid: 'p', id: 'plant_bonsai', u: 21, v: 9);
    final layout = RoomLayout([table, side, big, small, plant]);
    for (final p in layout.items) {
      expect(layout.problem(p), RoomProblem.none, reason: p.id);
    }
    expect(layout.hostOf(big), table);
    final order = layout.drawOrder();
    expect(order.indexOf(big), order.indexOf(table) + 1);
    expect(order.indexOf(plant) > order.indexOf(big), isTrue);
    big.u = 21;
    expect(layout.problem(big), RoomProblem.needsSurface);
    big.u = 10;
    big.v = 4;
    expect(layout.problem(big), RoomProblem.needsSurface);
    final again = RoomPlaced(uid: 'c2', id: 'rug_gray', u: 20, v: 8);
    big
      ..u = 20
      ..v = 8;
    expect(RoomLayout([table, big, again]).problem(again), RoomProblem.overlap);
    expect(roomItemById['rug_gray']!.kind, RoomKind.cloth);
  });

  testWidgets('turning a desk to the other wall takes its things along', (tester) async {
    await _art(tester);
    await tester.runAsync(() async {
      await LocalStore.writeSetting('roomPlaced', [
        for (final p in roomStarter())
          if (p.id != 'bed_small_navy' && p.id != 'chair_gray') p.toJson(),
      ]);
    });
    final room = RoomController();
    final desk = room.placed.firstWhere((p) => p.id == 'desk_wood');
    final before = desk.copy();
    final guests = room.layout.guestsOf(desk);
    expect(guests.length, 3);
    final moved = await tester.runAsync(() => room.moveToWall(desk, left: !desk.item.backLeft(desk.look)));
    expect(moved, isTrue);
    await tester.runAsync(() => room.carry(desk, before, guests));
    final layout = room.layout;
    for (final g in guests) {
      expect(room.placed.contains(g), isTrue, reason: g.id);
      expect(layout.hostOf(g), desk, reason: g.id);
      expect(layout.problem(g), RoomProblem.none, reason: g.id);
    }
  });
}
