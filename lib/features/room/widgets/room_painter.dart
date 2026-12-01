import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:streak/features/room/data/room_art.dart';
import 'package:streak/features/room/data/room_catalog.dart';
import 'package:streak/features/room/data/room_item.dart';
import 'package:streak/features/room/data/room_layout.dart';

enum RoomWeather { day, night, rain }

class RoomScene {
  const RoomScene({
    required this.layout,
    required this.wall,
    required this.floor,
    required this.weather,
    this.selected,
    this.selectedValid = true,
    this.editing = false,
    this.sky = true,
    this.hints = const {},
    this.ghost,
    this.mood = 0,
  });

  final RoomLayout layout;
  final int wall;
  final int floor;
  final RoomWeather weather;
  final String? selected;
  final bool selectedValid;
  final bool editing;
  final bool sky;
  final Map<int, int> hints;
  final String? ghost;
  final int mood;
}

int roomFrame(RoomPlaced item, int tick) {
  final frames = item.art.frames;
  if (frames <= 1) return 0;
  final poke = item.poke;
  if (poke != null && tick - poke >= 0 && tick - poke < frames) {
    return tick - poke;
  }
  if (item.kind == RoomKind.clock) return tick % frames;
  final period = frames + 40 + item.uid.hashCode % 23;
  final t = (tick + item.uid.hashCode % 97) % period;
  return t < frames ? t : 0;
}

RoomPlaced? roomHit(
  RoomLayout layout,
  Offset p,
  int tick, {
  double tolerance = 0,
  String? prefer,
}) {
  final order = layout.drawOrder();
  bool solidAt(RoomPlaced item) {
    final box = item.bounds(layout.hostOf(item));
    if (!box.contains(p)) return false;
    var x = (p.dx - box.left).floor();
    final y = (p.dy - box.top).floor();
    final art = item.art;
    if (art.flip) x = art.w - 1 - x;
    x += roomFrame(item, tick) * art.w;
    return RoomArt.solid(art.path, x, y);
  }

  for (final item in order.reversed) {
    if (item.kind != RoomKind.rug && solidAt(item)) {
      if (item.kind == RoomKind.cloth && item.uid != prefer) {
        final host = layout.hostOf(item);
        if (host == null || host.uid != prefer) return host ?? item;
      }
      return item;
    }
  }
  if (prefer != null && tolerance > 0) {
    final chosen = layout.byUid(prefer);
    if (chosen != null &&
        chosen.bounds(layout.hostOf(chosen)).inflate(tolerance / 2).contains(p)) {
      return chosen;
    }
  }
  if (tolerance <= 0) {
    for (final item in order.reversed) {
      if (item.kind == RoomKind.rug && solidAt(item)) return item;
    }
    return null;
  }
  RoomPlaced? best;
  var bestDistance = double.infinity;
  for (final item in order.reversed) {
    if (item.kind == RoomKind.rug) continue;
    final box = item.bounds(layout.hostOf(item));
    if (!box.inflate(tolerance).contains(p)) continue;
    final dx = p.dx < box.left ? box.left - p.dx : (p.dx > box.right ? p.dx - box.right : 0.0);
    final dy = p.dy < box.top ? box.top - p.dy : (p.dy > box.bottom ? p.dy - box.bottom : 0.0);
    final d = dx * dx + dy * dy + box.width * box.height / 400;
    if (d < bestDistance) {
      bestDistance = d;
      best = item;
    }
  }
  if (best != null) return best;
  for (final item in order.reversed) {
    if (item.kind == RoomKind.rug && solidAt(item)) return item;
  }
  return null;
}

class RoomPainter extends CustomPainter {
  RoomPainter({
    required this.scene,
    required this.tick,
    this.photos = const {},
    this.origin = Offset.zero,
    this.pixel,
  }) : super(repaint: tick);

  final RoomScene scene;
  final ValueNotifier<int> tick;
  final Map<String, String> photos;
  final Offset origin;
  final double? pixel;

  static final Paint _pixel = Paint()..filterQuality = FilterQuality.none;

  static final Paint _ghost = Paint()
    ..filterQuality = FilterQuality.none
    ..color = const Color(0xB3FFFFFF);

  static const List<String> _heart = [
    '.##.##.',
    '#xx#xx#',
    '#xxxxx#',
    '.#xxx#.',
    '..#x#..',
    '...#...',
  ];

  static const List<String> _zed = [
    '####',
    '..#.',
    '.#..',
    '####',
  ];

  void _glyph(Canvas canvas, List<String> rows, Offset at, Map<String, Color> colors) {
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        final color = colors[rows[y][x]];
        if (color == null) continue;
        canvas.drawRect(Rect.fromLTWH(at.dx + x, at.dy + y, 1, 1), Paint()..color = color);
      }
    }
  }

  void _mood(Canvas canvas, RoomPlaced pet, Offset at, int t) {
    final phase = (t + pet.uid.hashCode % 50) % 72;
    if (phase >= 28) return;
    var mid = pet.art.w / 2;
    var head = 0.0;
    final columns = RoomArt.columns(pet.art);
    if (columns != null) {
      var best = 1 << 20;
      for (var c = 0; c < columns.length; c++) {
        final high = columns[c].$1;
        if (high >= 0 && high < best) {
          best = high;
          mid = c + 0.5;
        }
      }
      if (best < 1 << 20) head = best.toDouble();
    }
    final top = Offset(at.dx.roundToDouble(), at.dy.roundToDouble() + head);
    if (scene.mood > 0) {
      final rise = (phase ~/ 7).toDouble();
      _glyph(canvas, _heart, top + Offset((mid - 3.5).roundToDouble(), -9 - rise), const {
        '#': Color(0xFF3B1E2A),
        'x': Color(0xFFFF6F86),
      });
    } else {
      final rise = (phase ~/ 9).toDouble();
      _glyph(canvas, _zed, top + Offset((mid + 2).roundToDouble(), -6 - rise), const {'#': Color(0xA6E9E4F5)});
      if (phase >= 10) {
        _glyph(canvas, _zed, top + Offset((mid + 7).roundToDouble(), -12 - rise), const {'#': Color(0xFFE9E4F5)});
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = pixel ?? size.width / roomWidth;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    final t = tick.value;
    final weather = scene.weather;
    _night = weather == RoomWeather.night;
    _toned = RoomArt.toneReady([
      RoomArt.floor(scene.floor),
      RoomArt.wall(scene.wall),
      RoomArt.wallFront(scene.wall),
      _night ? RoomArt.skyNight : RoomArt.skyDay,
      for (final item in scene.layout.items) item.art.path,
    ], _night);

    _image(canvas, RoomArt.floor(scene.floor), const Offset(0, floorTop));
    if (weather == RoomWeather.rain) {
      final rain = RoomArt.image(RoomArt.rain);
      if (rain != null) {
        final frame = t % rainFrames;
        canvas.drawImageRect(
          rain,
          Rect.fromLTWH(frame * 38.0, 0, 38, 71),
          const Rect.fromLTWH(197, 24, 38, 71),
          _pixel,
        );
      }
    } else {
      _image(
        canvas,
        weather == RoomWeather.night ? RoomArt.skyNight : RoomArt.skyDay,
        const Offset(198, 25),
      );
    }
    _image(canvas, RoomArt.wall(scene.wall), Offset.zero);

    final layout = scene.layout;
    final order = layout.drawOrder();

    void draw(RoomPlaced item) {
      final host = layout.hostOf(item);
      var at = item.topLeft(host);
      final dropped = item.dropped;
      if (dropped != null && t - dropped >= 0 && t - dropped < 4) {
        at = at.translate(0, const [-3.0, -2.0, -1.0, 0.0][t - dropped]);
      }
      final picked = item.uid == scene.selected;
      if (picked) {
        final edge = scene.selectedValid
            ? const Color(0xFFFFFFFF)
            : const Color(0xFFFF4D42);
        for (final d in const [Offset(-1, 0), Offset(1, 0), Offset(0, -1), Offset(0, 1)]) {
          _tint(canvas, item, at + d, t, edge);
        }
      }
      _item(canvas, item, at, t, item.uid == scene.ghost ? _ghost : null);
      if (item.kind == RoomKind.pet && scene.mood != 0 && !scene.editing) {
        _mood(canvas, item, at, t);
      }
      if (dropped != null && t - dropped >= 0 && t - dropped < 6 && !item.kind.onWall) {
        _dust(canvas, item, host, t - dropped);
      }
      if (item.kind == RoomKind.photo) _photo(canvas, item, at);
      if (picked) {
        if (!scene.selectedValid) {
          _tint(canvas, item, at, t, const Color(0x66FF3B30));
        }
      }
      if (item.off) {
        return;
      }
      if (item.kind == RoomKind.lamp) {
        _glow(canvas, RoomArt.glowCone, at + Offset(item.art.w / 2 - 18.5, 1), 0.6);
      } else if (item.kind == RoomKind.glow) {
        _glow(canvas, RoomArt.glowRound, at + Offset(item.art.w / 2 - 14, -10), 0.7);
      }
    }

    for (final item in order) {
      if (item.kind == RoomKind.curtain) draw(item);
    }
    final nook = <RoomPlaced>{};
    for (final item in order) {
      if (item.kind == RoomKind.bench) {
        nook.add(item);
      } else if (item.kind.isSmall || item.kind == RoomKind.pet) {
        if (layout.hostOf(item)?.kind == RoomKind.bench) nook.add(item);
      }
    }
    for (final item in order) {
      if (nook.contains(item)) draw(item);
    }
    _image(canvas, RoomArt.wallFront(scene.wall), const Offset(216, 36));
    for (final item in order) {
      if (item.kind.onWall) draw(item);
    }
    for (final item in order) {
      if (item.kind == RoomKind.rug) draw(item);
    }
    if (scene.editing && scene.hints.isEmpty) _grid(canvas);
    _hints(canvas, false);
    final picked = scene.selected == null ? null : layout.byUid(scene.selected!);
    if (picked != null && !picked.kind.onWall && picked.kind != RoomKind.curtain) {
      _footprint(canvas, picked, layout.hostOf(picked));
    }
    for (final item in order) {
      if ((item.kind.isSolid || item.kind.isSmall) && !nook.contains(item)) draw(item);
    }
    _hints(canvas, true);
    if (weather == RoomWeather.rain || (_night && !_toned)) {
      _image(
        canvas,
        weather == RoomWeather.night ? RoomArt.filterNight : RoomArt.filterRain,
        Offset.zero,
      );
    }
    canvas.restore();
  }

  void _dust(Canvas canvas, RoomPlaced item, RoomPlaced? host, int step) {
    final lift = item.liftOn(host).toDouble();
    final corners = [
      roomPoint(item.u, item.v),
      roomPoint(item.u + item.a, item.v),
      roomPoint(item.u + item.a, item.v + item.b),
      roomPoint(item.u, item.v + item.b),
    ];
    final center = corners.reduce((a, b) => a + b) / 4;
    final paint = Paint()..color = Color.fromRGBO(240, 232, 220, 0.75 * (1 - step / 6));
    for (final corner in corners) {
      final dir = corner - center;
      final len = dir.distance == 0 ? 1.0 : dir.distance;
      final p = corner + dir / len * (1.0 + step * 1.6) - Offset(0, lift + step * 0.4);
      final size = step < 3 ? 2.0 : 1.0;
      canvas.drawRect(Rect.fromLTWH(p.dx.roundToDouble(), p.dy.roundToDouble(), size, size), paint);
    }
  }

  void _hints(Canvas canvas, bool lifted) {
    if (scene.hints.isEmpty) return;
    final path = Path();
    for (final entry in scene.hints.entries) {
      if ((entry.value > 0) != lifted) continue;
      final u = entry.key ~/ 32;
      final v = entry.key % 32;
      final lift = Offset(0, -entry.value.toDouble());
      path.addPolygon([
        roomPoint(u, v) + lift,
        roomPoint(u + 1, v) + lift,
        roomPoint(u + 1, v + 1) + lift,
        roomPoint(u, v + 1) + lift,
      ], true);
    }
    canvas.drawPath(path, Paint()..color = Color(lifted ? 0x2EFFFFFF : 0x24FFFFFF));
  }

  void _grid(Canvas canvas) {
    final line = Paint()
      ..color = const Color(0x22FFFFFF)
      ..strokeWidth = 0.5;
    for (var u = 0; u <= 32; u += 2) {
      final v1 = u >= 8 && u <= 16 ? 24 : 20;
      canvas.drawLine(roomPoint(u, 0), roomPoint(u, v1), line);
    }
    for (var v = 0; v <= 24; v += 2) {
      if (v <= 20) {
        canvas.drawLine(roomPoint(0, v), roomPoint(32, v), line);
      } else {
        canvas.drawLine(roomPoint(8, v), roomPoint(16, v), line);
      }
    }
  }

  void _footprint(Canvas canvas, RoomPlaced item, RoomPlaced? host) {
    final lift = item.liftOn(host).toDouble();
    final path = Path()
      ..addPolygon([
        roomPoint(item.u, item.v),
        roomPoint(item.u + item.a, item.v),
        roomPoint(item.u + item.a, item.v + item.b),
        roomPoint(item.u, item.v + item.b),
      ].map((p) => p.translate(0, -lift)).toList(), true);
    final color = scene.selectedValid
        ? const Color(0xFF4ADE80)
        : const Color(0xFFFF3B30);
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.35));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = color.withValues(alpha: 0.9),
    );
  }

  bool _night = false;
  bool _toned = false;

  ui.Image? _art(String path) {
    if (_toned && path != RoomArt.glowCone && path != RoomArt.glowRound) {
      return RoomArt.toned(path, _night) ?? RoomArt.image(path);
    }
    return RoomArt.image(path);
  }

  void _glow(Canvas canvas, String path, Offset at, double boost) {
    _image(canvas, path, at);
    if (!_night) return;
    final image = RoomArt.image(path);
    if (image == null) return;
    final spot = Offset(at.dx.roundToDouble(), at.dy.roundToDouble());
    var left = boost;
    while (left > 0) {
      final paint = Paint()
        ..filterQuality = FilterQuality.none
        ..blendMode = BlendMode.plus
        ..color = Color.fromRGBO(255, 255, 255, left > 1 ? 1 : left);
      canvas.drawImage(image, spot, paint);
      left -= 1;
    }
  }

  void _image(Canvas canvas, String path, Offset at) {
    final image = _art(path);
    if (image == null) return;
    canvas.drawImage(image, Offset(at.dx.roundToDouble(), at.dy.roundToDouble()), _pixel);
  }

  void _item(Canvas canvas, RoomPlaced item, Offset at, int t, [Paint? paint]) {
    final art = item.art;
    final image = _art(art.path);
    if (image == null) return;
    final frame = roomFrame(item, t);
    final src = Rect.fromLTWH(frame * art.w.toDouble(), 0, art.w.toDouble(), art.h.toDouble());
    final x = at.dx.roundToDouble();
    final y = at.dy.roundToDouble();
    if (art.flip) {
      canvas.save();
      canvas.translate(x + art.w, y);
      canvas.scale(-1, 1);
      canvas.drawImageRect(image, src, Offset.zero & src.size, paint ?? _pixel);
      canvas.restore();
    } else {
      canvas.drawImageRect(image, src, Offset(x, y) & src.size, paint ?? _pixel);
    }
  }

  void _tint(Canvas canvas, RoomPlaced item, Offset at, int t, Color color) {
    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    _item(canvas, item, at, t, paint);
  }

  void _photo(Canvas canvas, RoomPlaced item, Offset at) {
    final art = item.art;
    final mask = RoomArt.image(art.path.replaceFirst('.png', '_mask.png'));
    final source = photos[item.uid];
    final photo = source == null ? null : RoomArt.image(source);
    if (mask == null || photo == null) return;
    final x = at.dx.roundToDouble();
    final y = at.dy.roundToDouble();
    final box = Rect.fromLTWH(x, y, art.w.toDouble(), art.h.toDouble());
    canvas.saveLayer(box, Paint());
    if (art.flip) {
      canvas.save();
      canvas.translate(x + art.w, y);
      canvas.scale(-1, 1);
      canvas.drawImage(mask, Offset.zero, _pixel);
      canvas.restore();
    } else {
      canvas.drawImage(mask, Offset(x, y), _pixel);
    }
    final slope = art.leftWall ? -0.5 : 0.5;
    final width = art.w.toDouble();
    final height = art.h - width / 2;
    canvas.save();
    canvas.translate(x, art.leftWall ? y + width / 2 : y);
    canvas.transform(Float64List.fromList([
      1, slope, 0, 0,
      0, 1, 0, 0,
      0, 0, 1, 0,
      0, 0, 0, 1,
    ]));
    final target = Size(width, height);
    final imageSize = Size(photo.width.toDouble(), photo.height.toDouble());
    final fit = applyBoxFit(BoxFit.cover, imageSize, target);
    final src = Alignment.center.inscribe(fit.source, Offset.zero & imageSize);
    canvas.drawImageRect(
      photo,
      src,
      Offset.zero & target,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..blendMode = BlendMode.srcIn
        ..colorFilter = _night && _toned
            ? const ColorFilter.matrix([
                0.45, 0, 0, 0, 0,
                0, 0.4, 0, 0, 0,
                0, 0, 0.36, 0, 0,
                0, 0, 0, 1, 0,
              ])
            : null,
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(RoomPainter old) =>
      old.scene != scene ||
      old.photos != photos ||
      old.origin != origin ||
      old.pixel != pixel;
}
