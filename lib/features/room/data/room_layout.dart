import 'dart:ui';

import 'package:streak/features/room/data/room_art.dart';
import 'package:streak/features/room/data/room_catalog.dart';
import 'package:streak/features/room/data/room_item.dart';

const double roomWidth = 314;
const double roomHeight = 232;
const double floorTop = 68;
const int rightWallV = 20;
const Offset curtainAt = Offset(187, 12);

final Map<String, RoomItem> roomItemById = {
  for (final item in roomItems) item.id: item,
};

Offset roomPoint(num u, num v) => Offset(6.0 * (u + v), 127 + 3.0 * (u - v));

(double, double) roomCell(Offset p) {
  final s = p.dx / 6;
  final d = (p.dy - 127) / 3;
  return ((s + d) / 2, (s - d) / 2);
}

bool floorCell(int u, int v) =>
    (u >= 0 && u < 32 && v >= 0 && v < 20) ||
    (u >= 8 && u < 16 && v >= 20 && v < 24);

bool nookCell(int u, int v) => u >= 8 && u < 16 && v >= 20 && v < 24;

enum RoomProblem { none, outside, overlap, needsWall, needsSurface, nook, wall, window, rug, seat }

class RoomPlane {
  const RoomPlane(this.left, this.from, this.to, this.u);

  final bool left;
  final double from;
  final double to;
  final int u;

  double floorAt(double x) => left
      ? (u == 8 ? 175 - x / 2 : 127 - x / 2)
      : x / 2 + 7;
}

const List<RoomPlane> roomPlanes = [
  RoomPlane(true, 0, 120, 0),
  RoomPlane(true, 168, 192, 8),
  RoomPlane(false, 120, 168, 0),
  RoomPlane(false, 216, 312, 0),
];

const Rect curtainBox = Rect.fromLTWH(187, 12, 29, 92);

extension RoomItemRules on RoomItem {
  bool get hugsWall =>
      (kind == RoomKind.floor || kind == RoomKind.surface) &&
      (category == RoomCategory.beds ||
          category == RoomCategory.storage ||
          model.startsWith('desk'));

  bool backLeft(int look) {
    if (category == RoomCategory.beds) return look == 0;
    final art = looks[look];
    if (art.a < art.b) return true;
    if (art.b < art.a) return false;
    return look == 1;
  }

  int? get seatHeight => switch (model) {
        'bed' => 16,
        'bed_small' => 15,
        'sofa' => 10,
        'pouf' => 13,
        'bench' => 14,
        _ => null,
      };

  bool get onlyOnTop => const {
        'monitor',
        'keyboard',
        'lamp_table',
        'lamp_desk',
        'lamp_banker',
        'books',
        'books_open',
        'book',
        'books_upright',
        'photo_stand',
        'plant',
        'mat',
        'mat_big',
      }.contains(model);

  String? get clothFor => switch (model) {
        'mat' => 'side_table',
        'mat_big' => 'table',
        _ => null,
      };

  bool get shelters =>
      model == 'desk' ||
      model == 'desk_turned' ||
      model == 'table' ||
      model == 'side_table';

  int lookFor({required bool left}) {
    for (var i = 0; i < looks.length; i++) {
      if (kind.onWall ? looks[i].leftWall == left : backLeft(i) == left) {
        return i;
      }
    }
    return 0;
  }
}

class RoomPlaced {
  RoomPlaced({
    required this.uid,
    required this.id,
    this.look = 0,
    this.u = 0,
    this.v = 0,
    this.z = 0,
    this.photo = '',
    this.off = false,
  });

  factory RoomPlaced.fromJson(Map<dynamic, dynamic> json) => RoomPlaced(
        uid: json['uid'] as String,
        id: json['id'] as String,
        look: json['look'] as int? ?? 0,
        u: json['u'] as int? ?? 0,
        v: json['v'] as int? ?? 0,
        z: json['z'] as int? ?? 0,
        photo: json['photo'] as String? ?? '',
        off: json['off'] as bool? ?? false,
      );

  final String uid;
  final String id;
  int look;
  int u;
  int v;
  int z;
  String photo;
  bool off;
  int? poke;
  int? dropped;

  RoomItem get item => roomItemById[id]!;

  RoomLook get art => item.looks[look % item.looks.length];

  RoomKind get kind => item.kind;

  int get a => art.a;

  int get b => art.b;

  bool get leftWall => art.leftWall;

  Map<String, Object> toJson() => {
        'uid': uid,
        'id': id,
        'look': look,
        'u': u,
        'v': v,
        'z': z,
        if (photo.isNotEmpty) 'photo': photo,
        if (off) 'off': true,
      };

  RoomPlaced copy() => RoomPlaced(
        uid: uid,
        id: id,
        look: look,
        u: u,
        v: v,
        z: z,
        photo: photo,
        off: off,
      );

  bool covers(int cu, int cv) =>
      cu >= u && cu < u + a && cv >= v && cv < v + b;

  bool overlaps(RoomPlaced other) =>
      u < other.u + other.a &&
      other.u < u + a &&
      v < other.v + other.b &&
      other.v < v + b;

  bool inside(RoomPlaced host) =>
      u >= host.u &&
      v >= host.v &&
      u + a <= host.u + host.a &&
      v + b <= host.v + host.b;

  Offset get wallBase =>
      leftWall ? roomPoint(u == 8 ? 8 : 0, v) : roomPoint(u, rightWallV);

  Offset topLeft(RoomPlaced? host) {
    final art = this.art;
    if (kind == RoomKind.curtain) return curtainAt;
    if (kind == RoomKind.cloth && host != null) {
      final under = host.topLeft(null);
      final dx = ((host.art.w - art.w) / 2).roundToDouble();
      final dy = host.item.model == 'side_table' ? -1.0 : 1.0;
      return Offset(under.dx + dx, under.dy + dy);
    }
    if (kind.onWall) {
      final base = wallBase;
      final (ax, ay) = art.wallAnchor;
      return Offset(base.dx - ax, base.dy - z - ay);
    }
    final front = roomPoint(u + a, v);
    final lift = liftOn(host);
    final (ax, ay) = art.anchor;
    final settle = item.hugsWall && !art.anchored ? 2 : 0;
    return Offset(front.dx - ax, front.dy - ay - lift + settle);
  }

  int liftOn(RoomPlaced? host) => host == null
      ? 0
      : (kind == RoomKind.pet ? host.item.seatHeight ?? 0 : host.art.lift);

  Rect bounds(RoomPlaced? host) {
    final p = topLeft(host);
    return Rect.fromLTWH(p.dx, p.dy, art.w.toDouble(), art.h.toDouble());
  }
}

class RoomLayout {
  RoomLayout(this.items);

  final List<RoomPlaced> items;

  RoomPlaced? byUid(String uid) {
    for (final item in items) {
      if (item.uid == uid) return item;
    }
    return null;
  }

  bool get hasCurtain => items.any((o) => o.kind == RoomKind.curtain);

  RoomPlaced? hostOf(RoomPlaced small) {
    if (small.kind == RoomKind.pet) {
      for (final item in items) {
        if (item != small && item.item.seatHeight != null && small.inside(item)) {
          return item;
        }
      }
      return null;
    }
    if (!small.kind.isSmall) return null;
    for (final item in items) {
      final holds =
          item.kind == RoomKind.surface || item.kind == RoomKind.bench;
      if (holds && small.inside(item)) return item;
    }
    return null;
  }

  RoomPlaced? shelterOf(RoomPlaced pet) {
    if (pet.kind != RoomKind.pet) return null;
    for (final item in items) {
      if (item != pet &&
          item.item.shelters &&
          pet.art.h <= item.art.lift + 4 &&
          pet.inside(item)) {
        return item;
      }
    }
    return null;
  }

  List<RoomPlaced> guestsOf(RoomPlaced host) => [
        for (final item in items)
          if ((item.kind.isSmall || item.kind == RoomKind.pet) &&
              (hostOf(item) == host || shelterOf(item) == host))
            item,
      ];

  bool valid(RoomPlaced item) => problem(item) == RoomProblem.none;

  RoomProblem problem(RoomPlaced item) {
    final kind = item.kind;
    if (kind == RoomKind.curtain) {
      for (final o in items) {
        if (o == item) continue;
        if (o.kind == RoomKind.curtain) return RoomProblem.overlap;
        if (o.kind == RoomKind.bench) return RoomProblem.window;
        if (o.kind.onWall && o.bounds(null).overlaps(curtainBox)) {
          return RoomProblem.window;
        }
      }
      return RoomProblem.none;
    }
    if (kind.onWall) return _wallProblem(item);
    final host = hostOf(item);
    if (kind == RoomKind.cloth) {
      if (host == null ||
          host.item.model != item.item.clothFor ||
          host.u != item.u ||
          host.v != item.v) {
        return RoomProblem.needsSurface;
      }
      for (final o in items) {
        if (o != item && o.kind == RoomKind.cloth && hostOf(o) == host) {
          return RoomProblem.overlap;
        }
      }
      return RoomProblem.none;
    }
    for (var du = 0; du < item.a; du++) {
      for (var dv = 0; dv < item.b; dv++) {
        final cu = item.u + du;
        final cv = item.v + dv;
        if (!floorCell(cu, cv)) return RoomProblem.outside;
        final nook = nookCell(cu, cv);
        if (kind == RoomKind.bench && !nook) return RoomProblem.nook;
        if (nook && kind != RoomKind.bench) {
          final seated = kind.isSmall || kind == RoomKind.pet;
          if (!(seated && host?.kind == RoomKind.bench)) {
            return RoomProblem.nook;
          }
        }
      }
    }
    if (kind == RoomKind.bench && hasCurtain) return RoomProblem.window;
    if (kind.isSmall && host == null && item.item.onlyOnTop) {
      return RoomProblem.needsSurface;
    }
    if (kind == RoomKind.pet && host != null && !_seatOk(item, host)) {
      return RoomProblem.seat;
    }
    if ((kind.isSmall || kind == RoomKind.pet) && host != null && !_supported(item, host)) {
      return RoomProblem.seat;
    }
    if (kind.isSmall && host != null) {
      final covered = _covers(item, host);
      if (covered) return RoomProblem.overlap;
    }
    if (_outsideEdge(item, host)) return RoomProblem.outside;
    if (kind == RoomKind.rug) {
      for (final o in items) {
        if (o != item && o.kind == RoomKind.rug && o.overlaps(item)) {
          return RoomProblem.rug;
        }
      }
      return RoomProblem.none;
    }
    if (item.item.hugsWall) {
      final left = item.item.backLeft(item.look % item.item.looks.length);
      final flush = left
          ? item.u == 0
          : item.v + item.b == rightWallV &&
              (item.u + item.a <= 8 || item.u >= 16);
      if (!flush) return RoomProblem.needsWall;
    }
    for (final o in items) {
      if (o == item || o.kind.onWall || o.kind == RoomKind.rug) continue;
      if (o.kind == RoomKind.curtain || !o.overlaps(item)) continue;
      if (o.kind == RoomKind.cloth) continue;
      if (kind.isSmall) {
        if (o == host) continue;
        if (o.kind.isSmall && hostOf(o) != host) continue;
      } else if (o.kind.isSmall && hostOf(o) == item) {
        continue;
      }
      if (kind == RoomKind.pet && (o == host || o == shelterOf(item))) continue;
      if (o.kind == RoomKind.pet && (hostOf(o) == item || shelterOf(o) == item)) {
        continue;
      }
      return RoomProblem.overlap;
    }
    return RoomProblem.none;
  }

  bool _supported(RoomPlaced item, RoomPlaced host) {
    final columns = RoomArt.columns(item.art);
    if (columns == null) return true;
    final at = item.topLeft(host);
    final lift = item.liftOn(host);
    final edge = item.kind == RoomKind.pet ? 1.0 : 0.4;
    for (var c = 0; c < columns.length; c++) {
      final (_, bottom) = columns[c];
      if (bottom < 0) continue;
      var envelope = -1.0;
      for (var d = 0; d < columns.length; d++) {
        final other = columns[d].$2;
        if (other < 0) continue;
        final reach = other - (c - d).abs() / 2;
        if (reach > envelope) envelope = reach;
      }
      if (bottom < envelope - 3) continue;
      final p = Offset(at.dx + c + 0.5, at.dy + bottom + 0.5 + lift);
      final (u, v) = roomCell(p);
      if (u < host.u - edge ||
          u > host.u + host.a + edge ||
          v < host.v - edge ||
          v > host.v + host.b + edge) {
        return false;
      }
    }
    return true;
  }

  bool _seatOk(RoomPlaced pet, RoomPlaced host) {
    final model = host.item.model;
    var uLow = 0, uHigh = 0, vLow = 0, vHigh = 0;
    if (model == 'bed' || model == 'bed_small') {
      uLow = uHigh = vLow = vHigh = 1;
    } else if (model == 'sofa') {
      if (host.a >= host.b) {
        uLow = 1;
        uHigh = 2;
      } else {
        vLow = 2;
        vHigh = 1;
      }
    } else if (model == 'bench') {
      if (host.a >= host.b) {
        uLow = uHigh = 1;
      } else {
        vLow = vHigh = 1;
      }
    }
    return pet.u >= host.u + uLow &&
        pet.u + pet.a <= host.u + host.a - uHigh &&
        pet.v >= host.v + vLow &&
        pet.v + pet.b <= host.v + host.b - vHigh;
  }

  bool _covers(RoomPlaced item, RoomPlaced host) {
    final mine = item.bounds(host);
    for (final o in items) {
      if (o == item || !o.kind.isSmall || o.kind == RoomKind.cloth || hostOf(o) != host) continue;
      final theirs = o.bounds(host);
      final cut = mine.intersect(theirs);
      if (cut.width <= 0 || cut.height <= 0) continue;
      final area = cut.width * cut.height;
      final itemLater = _behind(o, item) || (!_behind(item, o) && (item.u + item.a - item.v) > (o.u + o.a - o.v));
      final under = itemLater ? theirs : mine;
      if (area > under.width * under.height * 0.4) return true;
    }
    return false;
  }

  bool _outsideEdge(RoomPlaced item, RoomPlaced? host) {
    final at = item.topLeft(host);
    final columns = RoomArt.columns(item.art);
    final x0 = at.dx.round();
    final y0 = at.dy.round();
    if (x0 < 0 || x0 + item.art.w > 313) return true;
    if (columns == null) return false;
    for (var c = 0; c < columns.length; c++) {
      final (_, bottom) = columns[c];
      if (bottom < 0) continue;
      final x = (x0 + c).toDouble();
      final edge = x <= 192 ? 127 + x / 2 + 3 : 223 - (x - 192) / 2 + 3;
      if (y0 + bottom > edge) return true;
    }
    return false;
  }

  RoomPlane? planeOf(RoomPlaced item) {
    final box = item.bounds(null);
    for (final plane in roomPlanes) {
      if (plane.left != item.leftWall) continue;
      if (plane.left && plane.u != (item.u == 8 ? 8 : 0)) continue;
      if (box.left >= plane.from && box.right <= plane.to + 1) return plane;
    }
    return null;
  }

  RoomProblem _wallProblem(RoomPlaced item) {
    final plane = planeOf(item);
    if (plane == null) return RoomProblem.wall;
    final at = item.topLeft(null);
    final columns = RoomArt.columns(item.art);
    final x0 = at.dx.round();
    final y0 = at.dy.round();
    if (columns != null) {
      for (var c = 0; c < columns.length; c++) {
        final (top, bottom) = columns[c];
        if (top < 0) continue;
        final x = (x0 + c).toDouble();
        final floor = plane.floorAt(x);
        if (y0 + top < floor - 64 || y0 + bottom > floor - 2) {
          return RoomProblem.wall;
        }
      }
    }
    final box = item.bounds(null);
    if (columns == null) {
      final a = plane.floorAt(box.left);
      final b = plane.floorAt(box.right);
      final high = a > b ? a : b;
      final low = a < b ? a : b;
      if (box.top < high - 64 || box.bottom > low - 1) return RoomProblem.wall;
    }
    if (hasCurtain && box.overlaps(curtainBox)) return RoomProblem.window;
    for (final o in items) {
      if (o == item || !o.kind.onWall || o.leftWall != item.leftWall) continue;
      if (o.bounds(null).deflate(1).overlaps(box.deflate(1))) {
        return RoomProblem.overlap;
      }
    }
    return RoomProblem.none;
  }

  List<RoomPlaced> drawOrder() {
    final walls = [
      for (final item in items)
        if (item.kind.onWall || item.kind == RoomKind.curtain) item,
    ];
    final rugs = [
      for (final item in items)
        if (item.kind == RoomKind.rug) item,
    ]..sort((p, q) => (p.u - p.v).compareTo(q.u - q.v));
    final guests = <RoomPlaced, List<RoomPlaced>>{};
    final beneath = <RoomPlaced, List<RoomPlaced>>{};
    final solids = <RoomPlaced>[];
    for (final item in items) {
      if (item.kind == RoomKind.pet) {
        final host = hostOf(item);
        final shelter = shelterOf(item);
        if (host != null) {
          (guests[host] ??= []).add(item);
          continue;
        }
        if (shelter != null) {
          (beneath[shelter] ??= []).add(item);
          continue;
        }
        solids.add(item);
      } else if (item.kind.isSmall) {
        final host = hostOf(item);
        if (host != null) {
          (guests[host] ??= []).add(item);
          continue;
        }
        solids.add(item);
      } else if (item.kind.isSolid) {
        solids.add(item);
      }
    }
    final out = <RoomPlaced>[...walls, ...rugs];
    for (final item in _sorted(solids)) {
      final under = beneath[item];
      if (under != null) out.addAll(_sorted(under));
      out.add(item);
      final mine = guests[item];
      if (mine == null) continue;
      out.addAll(mine.where((g) => g.kind == RoomKind.cloth));
      out.addAll(_sorted([for (final g in mine) if (g.kind != RoomKind.cloth) g]));
    }
    return out;
  }

  static bool _behind(RoomPlaced p, RoomPlaced q) {
    final px0 = p.u + p.v, px1 = p.u + p.a + p.v + p.b;
    final qx0 = q.u + q.v, qx1 = q.u + q.a + q.v + q.b;
    if (px1 <= qx0 || qx1 <= px0) return false;
    if (p.u + p.a <= q.u) return true;
    if (q.v + q.b <= p.v) return true;
    return false;
  }

  static List<RoomPlaced> _sorted(List<RoomPlaced> list) {
    final pending = [...list]..sort((p, q) {
        final r = (p.u + p.a - p.v).compareTo(q.u + q.a - q.v);
        return r != 0 ? r : p.uid.compareTo(q.uid);
      });
    final out = <RoomPlaced>[];
    while (pending.isNotEmpty) {
      var pick = 0;
      for (var i = 0; i < pending.length; i++) {
        final candidate = pending[i];
        var free = true;
        for (final other in pending) {
          if (other != candidate && _behind(other, candidate)) {
            free = false;
            break;
          }
        }
        if (free) {
          pick = i;
          break;
        }
      }
      out.add(pending.removeAt(pick));
    }
    return out;
  }
}
