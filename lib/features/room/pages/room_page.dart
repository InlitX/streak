import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/home_shell.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/cover_storage.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/pages/focus_page.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/room/data/coin_ledger.dart';
import 'package:streak/features/room/data/room_goals.dart';
import 'package:streak/features/room/widgets/room_goals_sheet.dart';
import 'package:streak/features/room/data/room_art.dart';
import 'package:streak/features/room/data/room_catalog.dart';
import 'package:streak/features/room/data/room_item.dart';
import 'package:streak/features/room/data/room_layout.dart';
import 'package:streak/features/room/data/room_names.dart';
import 'package:streak/features/room/state/room_controller.dart';
import 'package:streak/features/room/widgets/room_painter.dart';
import 'package:streak/features/room/widgets/room_shop.dart';
import 'package:streak/features/room/widgets/room_stage.dart';
import 'package:streak/features/room/widgets/room_view.dart';
import 'package:streak/features/todos/state/todos_controller.dart';

class RoomPage extends StatefulWidget implements FullWidthPage {
  const RoomPage({super.key});

  @override
  State<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends State<RoomPage> {
  final _ticker = RoomTicker();
  final _zoom = RoomZoom();
  bool _editing = false;
  bool? _shown;

  bool get _upright {
    final size = MediaQuery.sizeOf(context);
    return size.width <= size.height;
  }
  String? _selected;
  RoomPlaced? _before;
  RoomPlaced? _drag;
  Offset _dragFrom = Offset.zero;
  RoomPlaced? _dragStart;
  List<RoomPlaced> _guests = const [];
  List<(int, int)> _guestStart = const [];
  String _lastSpot = '';
  int _balance = 0;
  CoinLedger _ledger = CoinLedger.empty;
  int _best = 0;
  String _goalSig = '';

  void _goals() {
    final done = roomGoalsDone(_ledger, _best);
    final sig = '${done.length}';
    if (sig == _goalSig) return;
    _goalSig = sig;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final keys = [for (final g in done) g.key];
      final saved = LocalStore.setting<List<dynamic>?>('roomGoalsSeen', null);
      LocalStore.writeSetting('roomGoalsSeen', keys);
      if (saved == null) {
        if (_balance > 0) _welcome();
        return;
      }
      final seen = saved.whereType<String>().toSet();
      final fresh = [for (final g in done) if (!seen.contains(g.key)) g];
      if (fresh.isEmpty) return;
      final l = context.l10n;
      final coins = fresh.fold(0, (sum, g) => sum + g.reward);
      HapticFeedback.mediumImpact();
      _say(
        fresh.length == 1
            ? l.room_goal_toast('${roomGoalName(context, fresh.first.kind)} ${fresh.first.target}', '$coins')
            : l.room_goals_toast(fresh.length, '$coins'),
        bad: false,
        icon: LucideIcons.trophy,
        long: true,
      );
    });
  }

  Future<void> _welcome() async {
    final l = context.l10n;
    final island = LocalStore.setting<int>('islandSpent', 0) > 0 ||
        LocalStore.settingMap('islandOwned').isNotEmpty;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: roomCard,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: roomAccent(context).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(island ? LucideIcons.house : LucideIcons.coins, size: 32, color: roomAccent(context)),
              ),
              const SizedBox(height: 16),
              Text(
                island ? l.room_welcome_island : l.room_welcome,
                textAlign: TextAlign.center,
                style: sheetTitleStyle(context, color: roomInk),
              ),
              const SizedBox(height: 8),
              Text(
                island ? l.room_welcome_island_body('$_balance') : l.room_welcome_body('$_balance'),
                textAlign: TextAlign.center,
                style: sheetBodyStyle(context, color: roomInk.withValues(alpha: 0.75)),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: roomAccent(context),
                    foregroundColor: roomOnAccent(context),
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () => Navigator.of(sheet).pop(),
                  icon: const Icon(LucideIcons.paintbrush, size: 18),
                  label: Text(l.room_welcome_go, style: sheetActionStyle(context, color: roomOnAccent(context))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _coins() => showRoomCoins(context, ledger: _ledger, bestStreak: _best, balance: _balance);
  final List<List<RoomPlaced>> _history = [];
  String? _toast;
  bool _toastBad = true;
  IconData? _toastIcon;
  Timer? _toastTimer;

  void _remember() {
    if (_selected == roomTrial) return;
    _history.add(_room.snapshot());
    if (_history.length > 30) _history.removeAt(0);
  }

  Future<void> _undo() async {
    if (_history.isEmpty) return;
    final last = _history.removeLast();
    setState(() => _selected = null);
    HapticFeedback.selectionClick();
    await _room.restore(last);
  }
  bool _ready = false;
  String _loadedKey = '';
  String _hintKey = '';
  Map<int, int> _hintCells = const {};

  Map<int, int> _hints(RoomController room) {
    final item = _current;
    if (!_editing || item == null || item.kind.onWall || item.kind == RoomKind.curtain) {
      _hintKey = '';
      return _hintCells = const {};
    }
    final model = item.item;
    final guests = room.layout.guestsOf(item).toSet();
    final others = [
      for (final o in room.placed)
        if (o != item && !guests.contains(o)) o,
    ];
    final key = [
      item.uid,
      model.hugsWall ? '' : item.look,
      for (final o in others) '${o.uid}${o.look}.${o.u}.${o.v}.${o.z}',
    ].join('|');
    if (key == _hintKey) return _hintCells;
    _hintKey = key;
    final probe = item.copy();
    final trial = RoomLayout([...others, probe]);
    final looks = model.hugsWall ? [for (var l = 0; l < model.looks.length; l++) l] : [item.look];
    final out = <int, int>{};
    for (final look in looks) {
      probe.look = look;
      for (var u = 0; u < 32; u++) {
        for (var v = 0; v < 24; v++) {
          if (!floorCell(u, v)) continue;
          probe
            ..u = u
            ..v = v;
          if (!trial.valid(probe)) continue;
          final lift = probe.liftOn(trial.hostOf(probe));
          for (var du = 0; du < probe.a; du++) {
            for (var dv = 0; dv < probe.b; dv++) {
              final cell = (u + du) * 32 + v + dv;
              final was = out[cell];
              if (was == null || lift > was) out[cell] = lift;
            }
          }
        }
      }
    }
    return _hintCells = out;
  }

  @override
  void dispose() {
    _held?.dropTrial(quiet: true);
    _toastTimer?.cancel();
    _ticker.dispose();
    _zoom.dispose();
    super.dispose();
  }

  RoomController get _room => context.read<RoomController>();

  RoomController? _held;

  int _mood(List<Habit> habits) {
    final today = AppClock.today();
    var due = 0;
    var done = 0;
    for (final habit in habits) {
      if (habit.tracking || habit.kind == HabitKind.negative) continue;
      if (!habit.isScheduledOn(today) || habit.isVacationOn(today)) continue;
      due++;
      if (habit.isCompletedOn(today)) done++;
    }
    if (due == 0) return 0;
    if (done == due) return 1;
    return done == 0 ? -1 : 0;
  }

  RoomPlaced? get _current =>
      _selected == null ? null : _room.layout.byUid(_selected!);

  void _ensureArt(RoomController room) {
    final key = [
      room.wall,
      room.floor,
      for (final item in room.placed) '${item.art.path}${item.photo}',
    ].join('|');
    if (key == _loadedKey) return;
    _loadedKey = key;
    Future.wait([
      loadRoomArt(room.layout, room.wall, room.floor),
      for (final item in room.placed)
        if (item.kind == RoomKind.photo)
          item.photo.isEmpty
              ? RoomArt.load(RoomArt.defaultPhoto)
              : RoomArt.loadFile(item.photo),
    ]).then((_) {
      if (mounted) setState(() => _ready = true);
      RoomArt.loadAll(RoomArt.shop);
    });
  }

  Map<String, String> _photos(RoomController room) => {
        for (final item in room.placed)
          if (item.kind == RoomKind.photo)
            item.uid: item.photo.isEmpty ? RoomArt.defaultPhoto : item.photo,
      };

  String _problemText(RoomProblem problem) {
    final l = context.l10n;
    return switch (problem) {
      RoomProblem.needsWall => l.room_needs_wall,
      RoomProblem.needsSurface => l.room_needs_surface,
      RoomProblem.seat => l.room_seat,
      RoomProblem.wall => l.room_on_wall,
      RoomProblem.window => l.room_by_window,
      RoomProblem.nook => l.room_nook,
      RoomProblem.rug => l.room_rug_overlap,
      RoomProblem.overlap => l.room_overlap,
      _ => l.room_invalid,
    };
  }

  void _restore(RoomPlaced item, RoomPlaced from) {
    item
      ..look = from.look
      ..u = from.u
      ..v = from.v
      ..z = from.z;
  }

  void _select(RoomPlaced? item) {
    if (_selected == roomTrial && item?.uid != roomTrial) _room.dropTrial();
    setState(() {
      _selected = item?.uid;
      _before = item?.copy();
    });
    if (item != null) HapticFeedback.selectionClick();
  }

  void _toggleEdit() {
    _room.dropTrial();
    setState(() {
      _editing = !_editing;
      _selected = null;
      if (!_editing) _history.clear();
    });
  }

  void _say(String text, {bool bad = true, IconData? icon, bool long = false}) {
    _toastTimer?.cancel();
    setState(() {
      _toast = text;
      _toastBad = bad;
      _toastIcon = icon;
    });
    _toastTimer = Timer(Duration(milliseconds: long ? 3200 : 1800), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  Future<void> _tap(Offset p, double tolerance) async {
    final hit = roomHit(
      _room.layout,
      p,
      _ticker.tick.value,
      tolerance: _editing ? tolerance : tolerance / 2,
      prefer: _selected,
    );
    if (_editing) {
      final current = _current;
      if (_selected == roomTrial && hit != null && hit.uid != roomTrial) return;
      if (hit == null && current != null && current.kind != RoomKind.curtain) {
        final (cu, cv) = roomCell(p);
        final onFloor = floorCell(cu.floor(), cv.floor());
        final onWall = p.dx >= 0 && p.dx <= roomWidth && p.dy >= 0 && p.dy <= 130 && !onFloor;
        if (current.kind.onWall ? onWall : onFloor) {
          _moveTo(current, p);
          return;
        }
      }
      _select(hit);
      return;
    }
    if (hit == null) {
      setState(() => _shown = !(_shown ?? _upright));
      return;
    }
    if (hit.kind == RoomKind.lamp || hit.kind == RoomKind.glow) {
      hit.off = !hit.off;
      HapticFeedback.lightImpact();
      await _room.save();
    } else if (hit.kind == RoomKind.pet) {
      hit.poke = _ticker.tick.value;
      HapticFeedback.selectionClick();
      setState(() {});
    } else if (hit.kind == RoomKind.clock) {
      await AppNavigator.push(const FocusPage());
    } else if (hit.item.model == 'monitor') {
      HapticFeedback.selectionClick();
      HomeShell.showToday();
    } else if (hit.kind == RoomKind.photo) {
      final path = await CoverStorage.pick();
      if (path == null || !mounted) return;
      await _room.setPhoto(hit, path);
    }
  }

  void _moveTo(RoomPlaced item, Offset p) {
    final host = _room.layout.hostOf(item);
    _drag = item;
    _dragStart = item.copy();
    _dragFrom = item.kind.onWall
        ? item.bounds(null).center
        : roomPoint(item.u + item.a / 2, item.v + item.b / 2) - Offset(0, item.liftOn(host).toDouble());
    _guests = _room.layout.guestsOf(item);
    _guestStart = [for (final g in _guests) (g.u, g.v)];
    _remember();
    _dragMove(p);
    _dragEnd();
  }

  void _longPress(Offset p, double tolerance) {
    final hit = roomHit(_room.layout, p, _ticker.tick.value, tolerance: tolerance);
    if (hit == null) return;
    HapticFeedback.mediumImpact();
    setState(() => _editing = true);
    _select(hit);
  }

  bool _dragBegin(Offset p, double tolerance) {
    if (!_editing) return false;
    var hit = roomHit(
      _room.layout,
      p,
      _ticker.tick.value,
      tolerance: tolerance,
      prefer: _selected,
    );
    if (hit != null && hit.kind == RoomKind.cloth && hit.uid != _selected) {
      hit = _room.layout.hostOf(hit) ?? hit;
    }
    if (hit == null ||
        hit.kind == RoomKind.curtain ||
        (_selected == roomTrial && hit.uid != roomTrial)) {
      _drag = null;
      return false;
    }
    if (hit.uid != _selected) _select(hit);
    _drag = hit;
    _dragFrom = p;
    _dragStart = hit.copy();
    _remember();
    _guests = _room.layout.guestsOf(hit);
    _guestStart = [for (final g in _guests) (g.u, g.v)];
    _lastSpot = '';
    return true;
  }

  void _snapCloth(RoomPlaced cloth) {
    RoomPlaced? best;
    var bestDistance = 3.5 * 3.5;
    for (final table in _room.placed) {
      if (table.item.model != cloth.item.clothFor) continue;
      final du = (table.u - cloth.u).toDouble();
      final dv = (table.v - cloth.v).toDouble();
      final d = du * du + dv * dv;
      if (d < bestDistance) {
        bestDistance = d;
        best = table;
      }
    }
    if (best == null) return;
    cloth
      ..u = best.u
      ..v = best.v;
  }

  void _dragMove(Offset p) {
    final item = _drag;
    final start = _dragStart;
    if (item == null || start == null) return;
    final dx = p.dx - _dragFrom.dx;
    final dy = p.dy - _dragFrom.dy;
    if (item.kind.onWall) {
      _restore(item, start);
      final from = item.topLeft(null);
      final tx = from.dx + dx;
      final ty = from.dy + dy;
      final (ax, ay) = item.art.wallAnchor;
      if (item.leftWall) {
        final plane = tx + item.art.w / 2 > 150 ? 8 : 0;
        item
          ..u = plane
          ..v = ((tx + ax) / 6 - plane).round();
      } else {
        item.u = ((tx + ax) / 6 - rightWallV).round();
      }
      item.z = (item.wallBase.dy - ty - ay).round();
    } else {
      final (u0, v0) = roomCell(_dragFrom);
      final (u1, v1) = roomCell(p);
      final du = u1 - u0;
      final dv = v1 - v0;
      final model = item.item;
      if (model.hugsWall) {
        final cu = start.u + start.a / 2 + du;
        final cv = start.v + start.b / 2 + dv;
        final left = cu < rightWallV - cv;
        item.look = model.lookFor(left: left);
        if (left) {
          item
            ..u = 0
            ..v = (cv - item.b / 2).round().clamp(0, rightWallV - item.b);
        } else {
          item
            ..v = rightWallV - item.b
            ..u = (cu - item.a / 2).round().clamp(0, 32 - item.a);
        }
      } else {
        item
          ..u = start.u + du.round()
          ..v = start.v + dv.round();
        if (item.kind == RoomKind.cloth) _snapCloth(item);
      }
      for (var i = 0; i < _guests.length; i++) {
        _guests[i]
          ..u = _guestStart[i].$1 + item.u - start.u
          ..v = _guestStart[i].$2 + item.v - start.v;
      }
    }
    final spot = '${item.look}|${item.u}|${item.v}|${item.z}';
    if (spot != _lastSpot) {
      _lastSpot = spot;
      HapticFeedback.selectionClick();
    }
    setState(() {});
  }

  void _dragEnd() {
    final item = _drag;
    _drag = null;
    if (item == null) return;
    final layout = _room.layout;
    var problem = layout.problem(item);
    if (problem == RoomProblem.none) {
      for (final guest in _guests) {
        if (layout.problem(guest) == RoomProblem.outside) {
          problem = RoomProblem.outside;
          break;
        }
      }
    }
    if (problem != RoomProblem.none && _before != null) {
      _restore(item, _before!);
      for (var i = 0; i < _guests.length; i++) {
        _guests[i]
          ..u = _guestStart[i].$1
          ..v = _guestStart[i].$2;
      }
      HapticFeedback.heavyImpact();
      if (_history.isNotEmpty && item.uid != roomTrial) _history.removeLast();
      _say(_problemText(problem));
    } else {
      _before = item.copy();
      item.dropped = _ticker.tick.value;
      HapticFeedback.lightImpact();
      _room.save();
    }
    setState(() {});
  }

  Future<void> _rotate() async {
    final item = _current;
    if (item == null) return;
    _remember();
    final model = item.item;
    final l = context.l10n;
    final keep = item.copy();
    final guests = _room.layout.guestsOf(item);
    if (item.kind.onWall || model.hugsWall) {
      final left = item.kind.onWall ? item.leftWall : model.backLeft(item.look);
      final ok = await _room.moveToWall(item, left: !left);
      if (!mounted) return;
      if (!ok) {
        _say(l.room_swap_none);
      } else {
        await _room.carry(item, keep, guests);
      }
    } else {
      if (model.looks.length < 2) return;
      item.look = (item.look + 1) % model.looks.length;
      if (!_room.layout.valid(item) && !await _room.nudge(item)) {
        _restore(item, keep);
        if (mounted) _say(l.room_swap_none);
      } else {
        await _room.carry(item, keep, guests);
      }
    }
    _before = item.copy();
    HapticFeedback.selectionClick();
    if (mounted) setState(() {});
  }

  Future<void> _buyTrial() async {
    final placed = await _room.commitTrial(_balance);
    if (placed == null || !mounted) return;
    placed.dropped = _ticker.tick.value;
    HapticFeedback.mediumImpact();
    setState(() {
      _selected = placed.uid;
      _before = placed.copy();
    });
    _say(context.l10n.room_bought, bad: false, icon: LucideIcons.sparkles);
  }

  Future<void> _pickPhoto() async {
    final item = _current;
    if (item == null) return;
    final path = await CoverStorage.pick();
    if (path == null || !mounted) return;
    await _room.setPhoto(item, path);
  }

  Future<void> _putAway() async {
    final item = _current;
    if (item == null) return;
    _remember();
    setState(() => _selected = null);
    await _room.putAway(item);
    if (mounted) _say(context.l10n.room_put_away_done, bad: false);
  }

  Future<void> _swap() async {
    final item = _current;
    if (item == null) return;
    final next = await showModalBottomSheet<RoomItem>(
      context: context,
      backgroundColor: roomCard,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _SwapSheet(current: item, room: _room, balance: _balance),
    );
    if (next == null || !mounted) return;
    _remember();
    final placed = await _room.swap(item, next, _balance);
    if (!mounted) return;
    if (placed == null) {
      _say(context.l10n.room_swap_none);
      return;
    }
    setState(() {
      _selected = placed.uid;
      _before = placed.copy();
    });
  }

  Future<void> _shop() async {
    final room = _room;
    if (_selected == roomTrial) _select(null);
    final pick = await openRoomShop(
      context,
      room: room,
      balance: _balance,
      ledger: _ledger,
      bestStreak: _best,
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case RoomPickStyle(:final key):
        if (room.ownsStyle(key)) {
          await room.useStyle(key);
        } else if (_balance >= roomStylePrice) {
          await room.buyStyle(key);
        }
      case RoomPickTry(:final item):
        final placed = room.preview(item);
        if (placed == null) {
          final l = context.l10n;
          _say(
            item.kind == RoomKind.cloth
                ? (item.model == 'mat' ? l.room_hint_cloth_small : l.room_hint_cloth_big)
                : l.room_no_space,
            bad: false,
          );
          return;
        }
        placed.dropped = _ticker.tick.value;
        HapticFeedback.lightImpact();
        setState(() {
          _editing = true;
          _selected = placed.uid;
          _before = placed.copy();
        });
      case RoomPickItem(:final item):
        RoomPlaced? placed;
        final bought = room.stored(item.id) <= 0;
        if (room.stored(item.id) > 0) {
          placed = await room.place(item.id);
        } else if (_balance >= item.price) {
          placed = await room.buy(item);
        } else {
          return;
        }
        if (!mounted) return;
        if (placed == null) {
          final l = context.l10n;
          _say(
            item.kind == RoomKind.cloth
                ? (item.model == 'mat' ? l.room_cloth_no_table_small : l.room_cloth_no_table_big)
                : l.room_no_space,
            bad: false,
            long: item.kind == RoomKind.cloth,
          );
          return;
        }
        placed.dropped = _ticker.tick.value;
        HapticFeedback.lightImpact();
        setState(() {
          _editing = true;
          _selected = placed!.uid;
          _before = placed.copy();
        });
        if (bought) _say(context.l10n.room_bought, bad: false, icon: LucideIcons.sparkles);
    }
  }

  IconData get _weatherIcon => switch (_room.weatherMode) {
        1 => LucideIcons.sun,
        2 => LucideIcons.moon,
        3 => LucideIcons.cloudRain,
        4 => LucideIcons.square,
        _ => LucideIcons.sunMoon,
      };

  String _weatherLabel(BuildContext context) => switch (_room.weatherMode) {
        1 => context.l10n.room_weather_day,
        2 => context.l10n.room_weather_night,
        3 => context.l10n.room_weather_rain,
        4 => context.l10n.room_weather_plain,
        _ => context.l10n.room_weather_auto,
      };

  @override
  Widget build(BuildContext context) {
    final room = context.watch<RoomController>();
    _held = room;
    if (_selected == roomTrial && room.trial == null) _selected = null;
    final ledger = room.ledgerFor(
      context.watch<HabitsController>().withArchived,
      context.select<FocusController, List<FocusSession>>((f) => f.sessions),
      context.read<TodosController>().all,
      context.select<TodosController, int>((t) => t.doneCount),
    );
    _balance = room.balanceFrom(ledger);
    _ledger = ledger;
    _best = roomBestStreak(context.watch<HabitsController>().withArchived);
    _goals();
    _ensureArt(room);
    final layout = room.layout;
    final current = _current;
    final scene = RoomScene(
      layout: layout,
      wall: room.wall,
      floor: room.floor,
      weather: room.weather,
      selected: _editing ? _selected : null,
      selectedValid: current == null || layout.valid(current),
      editing: _editing,
      sky: !room.plainSky,
      hints: _hints(room),
      ghost: room.trial?.uid,
      mood: _mood(context.watch<HabitsController>().habits),
    );
    final l = context.l10n;

    final padding = MediaQuery.paddingOf(context);
    final shown = _editing || (_shown ?? _upright);
    final roomy = _editing || (shown && _upright);
    return Scaffold(
      backgroundColor: roomBackdropColor(room.weather),
      body: Stack(
        children: [
          Positioned.fill(
            child: !_ready
                ? const Center(child: CircularProgressIndicator())
                : RoomStage(
                    scene: scene,
                    tick: _ticker.tick,
                    photos: _photos(room),
                    onTap: _tap,
                    onLongPress: _longPress,
                    onDragStart: _dragBegin,
                    onDragUpdate: _dragMove,
                    onDragEnd: _dragEnd,
                    zoom: _zoom,
                    insets: EdgeInsets.only(
                      top: padding.top + (roomy ? 64 : 8),
                      bottom: padding.bottom + (roomy ? 150 : 8),
                    ),
                  ),
          ),
          Positioned(
            left: 12,
            right: 16,
            top: padding.top + 8,
            child: IgnorePointer(
              ignoring: !shown,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: shown ? 1 : 0,
                child: Row(
              children: [
                _Floating(
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(LucideIcons.arrowLeft, color: roomInk),
                  ),
                ),
                if (_editing && _selected != roomTrial) ...[
                  const SizedBox(width: 8),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: _history.isEmpty ? 0.35 : 1,
                    child: _Floating(
                      child: IconButton(
                        tooltip: l.room_undo,
                        onPressed: _history.isEmpty ? null : _undo,
                        icon: const Icon(LucideIcons.undo2, color: roomInk),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 10),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Text(
                      _editing ? l.room_decorate : l.room_title,
                      key: ValueKey(_editing),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sheetTitleStyle(context, color: roomInk).copyWith(
                        shadows: const [Shadow(color: Color(0x80000000), blurRadius: 8)],
                      ),
                    ),
                  ),
                ),
                _Floating(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: _coins,
                    child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: _balance.toDouble()),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => RoomCoins(value: value.round(), size: 15),
                    ),
                  ),
                  ),
                ),
              ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: padding.bottom + (_editing && current != null ? 168 : 92),
            child: IgnorePointer(
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.92, end: 1.0).animate(animation),
                      child: child,
                    ),
                  ),
                  child: _toast == null
                      ? const SizedBox.shrink()
                      : _Toast(key: ValueKey(_toast), text: _toast!, bad: _toastBad, icon: _toastIcon),
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: padding.bottom + 12,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(animation),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey('${_editing}_${current?.uid}_${shown}_$roomy'),
                child: _editing
                    ? _editBar(context, current)
                    : roomy
                    ? _viewBar(context)
                    : _cornerBar(context, shown),
              ),
            ),
          ),
          if (roomy)
            Positioned(
              right: 16,
              top: padding.top + 68,
              child: _fitButton(),
            ),
        ],
      ),
    );
  }

  Widget _fitButton() => ListenableBuilder(
        listenable: _zoom,
        builder: (context, _) => AnimatedScale(
          scale: _zoom.zoomed ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutBack,
          child: _Floating(
            child: IconButton(
              onPressed: _zoom.zoomed ? _zoom.fit : null,
              icon: const Icon(LucideIcons.scan, size: 19, color: roomInk),
            ),
          ),
        ),
      );

  Widget _cornerBar(BuildContext context, bool shown) {
    final l = context.l10n;
    Widget small(IconData icon, String label, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(left: 8),
          child: _Floating(
            child: IconButton(
              tooltip: label,
              onPressed: onTap,
              icon: Icon(icon, color: roomInk),
            ),
          ),
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ListenableBuilder(
          listenable: _zoom,
          builder: (context, child) => _zoom.zoomed ? child! : const SizedBox.shrink(),
          child: _fitButton(),
        ),
        if (shown) ...[
          small(_weatherIcon, _weatherLabel(context), () {
            _room.cycleWeather();
            _say(_weatherLabel(context), bad: false, icon: _weatherIcon);
          }),
          small(LucideIcons.paintbrush, l.room_decorate, _toggleEdit),
          small(LucideIcons.store, l.room_shop, _shop),
        ],
        small(LucideIcons.ellipsis, l.room_show_buttons, () => setState(() => _shown = !shown)),
      ],
    );
  }

  Widget _viewBar(BuildContext context) {
    final l = context.l10n;
    return Row(
      children: [
        _RoundAction(
          icon: _weatherIcon,
          label: _weatherLabel(context),
          onTap: () {
            _room.cycleWeather();
            _say(_weatherLabel(context), bad: false, icon: _weatherIcon);
          },
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _BigButton(
            icon: LucideIcons.paintbrush,
            label: l.room_decorate,
            onTap: _toggleEdit,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _BigButton(
            icon: LucideIcons.store,
            label: l.room_shop,
            onTap: _shop,
            gold: true,
          ),
        ),
      ],
    );
  }

  Widget _editBar(BuildContext context, RoomPlaced? current) {
    final l = context.l10n;
    if (current == null) {
      return Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: const Color(0xE61F1C27),
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 4))],
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.hand, size: 18, color: roomInk.withValues(alpha: 0.7)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l.room_tap_hint,
                      style: sheetBodyStyle(context, color: roomInk.withValues(alpha: 0.8)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundAction(icon: LucideIcons.store, label: l.room_shop, onTap: _shop),
          const SizedBox(width: 8),
          _RoundAction(icon: LucideIcons.check, label: l.room_done, onTap: _toggleEdit, gold: true),
        ],
      );
    }
    final model = current.item;
    final wallSwitch = current.kind.onWall || model.hugsWall;
    final turns = wallSwitch || model.looks.length > 1;
    final trying = current.uid == roomTrial;
    final afford = _balance >= model.price;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xEB1F1C27),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 16, offset: Offset(0, 4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: roomBack,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: RoomSprite(look: current.art, size: 38),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      roomModelName(l, model.model),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sheetHeadingStyle(context, size: 15, color: roomInk),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      trying ? l.room_try_hint : l.room_drag_hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sheetLabelStyle(context, size: 12, color: roomInk.withValues(alpha: 0.55)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (trying)
            Row(
              children: [
                if (turns)
                  _SmallAction(
                    icon: wallSwitch ? LucideIcons.arrowLeftRight : LucideIcons.rotateCw,
                    label: wallSwitch ? l.room_other_wall : l.room_rotate,
                    onTap: _rotate,
                  ),
                if (turns) const SizedBox(width: 6),
                _SmallAction(icon: LucideIcons.x, label: l.cancel, onTap: () => _select(null)),
                const SizedBox(width: 10),
                Expanded(
                  child: Opacity(
                    opacity: afford ? 1 : 0.55,
                    child: _BigButton(
                      icon: afford ? LucideIcons.shoppingBag : LucideIcons.coins,
                      label: afford ? '${l.room_buy} · ${model.price}' : l.room_need('${model.price - _balance}'),
                      onTap: afford ? _buyTrial : () => HapticFeedback.heavyImpact(),
                      gold: true,
                    ),
                  ),
                ),
              ],
            )
          else
          Row(
            children: [
              if (turns)
                Expanded(
                  child: _SmallAction(
                    icon: wallSwitch ? LucideIcons.arrowLeftRight : LucideIcons.rotateCw,
                    label: wallSwitch ? l.room_other_wall : l.room_rotate,
                    onTap: _rotate,
                  ),
                ),
              if (current.kind == RoomKind.photo)
                Expanded(
                  child: _SmallAction(icon: LucideIcons.imagePlus, label: l.room_photo, onTap: _pickPhoto),
                ),
              if (current.kind != RoomKind.curtain)
                Expanded(
                  child: _SmallAction(icon: LucideIcons.replace, label: l.room_swap, onTap: _swap),
                ),
              Expanded(
                child: _SmallAction(icon: LucideIcons.packageOpen, label: l.room_put_away, onTap: _putAway),
              ),
              Expanded(
                child: _SmallAction(
                  icon: LucideIcons.check,
                  label: l.room_done,
                  onTap: () => _select(null),
                  gold: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SwapSheet extends StatelessWidget {
  const _SwapSheet({required this.current, required this.room, required this.balance});

  final RoomPlaced current;
  final RoomController room;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final mine = current.item;
    final options = [
      for (final item in roomItems)
        if (item.id != mine.id &&
            item.category == mine.category &&
            item.kind.onWall == mine.kind.onWall)
          item,
    ]..sort((p, q) {
        int rank(RoomItem i) => room.stored(i.id) > 0 ? 0 : (i.model == mine.model ? 1 : 2);
        final a = rank(p);
        final b = rank(q);
        if (a != b) return a.compareTo(b);
        final m = p.model.compareTo(q.model);
        return m != 0 ? m : p.price.compareTo(q.price);
      });
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.5,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(l.room_swap, style: sheetTitleStyle(context, color: roomInk)),
            ),
            Expanded(
              child: FutureBuilder<void>(
                future: RoomArt.loadAll([for (final o in options) o.looks.first.path]),
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 110,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.82,
                    ),
                    itemCount: options.length,
                    itemBuilder: (context, i) {
                      final item = options[i];
                      final stored = room.stored(item.id);
                      final ok = stored > 0 || balance >= item.price;
                      return Opacity(
                        opacity: ok ? 1 : 0.4,
                        child: Material(
                          color: roomBack,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: ok ? () => Navigator.of(context).pop(item) : null,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Column(
                                children: [
                                  Expanded(child: Center(child: RoomSprite(look: item.looks.first, size: 64))),
                                  stored > 0
                                      ? Text(l.room_owned, style: sheetLabelStyle(context, size: 11.5, color: roomAccent(context)))
                                      : RoomCoins(value: item.price, size: 11.5),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({super.key, required this.text, required this.bad, this.icon});

  final String text;
  final bool bad;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
      decoration: BoxDecoration(
        color: const Color(0xF21F1C27),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon ?? (bad ? LucideIcons.ban : LucideIcons.packageOpen),
            size: 15,
            color: bad ? const Color(0xFFFF7A70) : roomAccent(context),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: sheetLabelStyle(context, size: 12.5, color: roomInk),
            ),
          ),
        ],
      ),
    );
  }
}

class _Floating extends StatelessWidget {
  const _Floating({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xCC1F1C27),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: child,
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.icon, required this.label, required this.onTap, this.gold = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    final fg = gold ? roomOnAccent(context) : roomInk;
    return Material(
      color: gold ? roomAccent(context) : const Color(0xE61F1C27),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: fg),
              const SizedBox(width: 8),
              Text(label, style: sheetActionStyle(context, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.onTap, this.gold = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Material(
        color: gold ? roomAccent(context) : const Color(0xE61F1C27),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Icon(icon, size: 21, color: gold ? roomOnAccent(context) : roomInk),
          ),
        ),
      ),
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({required this.icon, required this.label, required this.onTap, this.gold = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: gold ? roomAccent(context) : roomCardHi,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 19, color: gold ? roomOnAccent(context) : roomInk),
            ),
            const SizedBox(height: 4),
            FittedBox(
              child: Text(
                label,
                maxLines: 1,
                style: sheetLabelStyle(context, size: 11.5, color: roomInk.withValues(alpha: 0.8)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
