import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:streak/features/room/data/room_art.dart';
import 'package:streak/features/room/widgets/room_painter.dart';

enum RoomSkyMode { day, night, rain }

RoomSkyMode roomSkyMode(RoomWeather weather) => switch (weather) {
      RoomWeather.day => RoomSkyMode.day,
      RoomWeather.night => RoomSkyMode.night,
      RoomWeather.rain => RoomSkyMode.rain,
    };

class _Look {
  const _Look({
    required this.sky,
    required this.haze,
    required this.ground,
    required this.groundEdge,
    required this.cloud,
    required this.tuft,
    required this.branch,
  });

  final Color sky;
  final Color haze;
  final Color ground;
  final Color groundEdge;
  final Color? cloud;
  final Color tuft;
  final String branch;
}

const Map<RoomSkyMode, _Look> _looks = {
  RoomSkyMode.day: _Look(
    sky: Color(0xFF7A7D9A),
    haze: Color(0xFF8C8FAA),
    ground: Color(0xFF535745),
    groundEdge: Color(0xFF61664F),
    cloud: Color(0xFFCDCFE4),
    tuft: Color(0xFF474B3B),
    branch: 'assets/room/sky/branch.png',
  ),
  RoomSkyMode.night: _Look(
    sky: Color(0xFF453B61),
    haze: Color(0xFF4F466B),
    ground: Color(0xFF504D54),
    groundEdge: Color(0xFF5B5860),
    cloud: null,
    tuft: Color(0xFF43414A),
    branch: 'assets/room/sky/branch_night.png',
  ),
  RoomSkyMode.rain: _Look(
    sky: Color(0xFF666984),
    haze: Color(0xFF737791),
    ground: Color(0xFF4C504B),
    groundEdge: Color(0xFF585C59),
    cloud: Color(0xFFA2A6BD),
    tuft: Color(0xFF3E3A3B),
    branch: 'assets/room/sky/branch.png',
  ),
};

const String roomMoon = 'assets/room/sky/moon.png';

List<String> get roomSkyAssets => [
      roomMoon,
      'assets/room/sky/branch.png',
      'assets/room/sky/branch_night.png',
    ];

class RoomSkyArt {
  RoomSkyArt._();

  static final Map<String, ui.Image> _clouds = {};
  static final Map<String, Future<void>> _loading = {};
  static final List<VoidCallback> _listeners = [];

  static ui.Image? cloud(RoomSkyMode mode, int index) => _clouds['$mode$index'];

  static void listen(VoidCallback callback) => _listeners.add(callback);

  static void forget(VoidCallback callback) => _listeners.remove(callback);

  static void prepare(RoomSkyMode mode) {
    final key = '$mode';
    if (_loading.containsKey(key)) return;
    _loading[key] = Future.wait([
      _build(mode),
      RoomArt.loadAll(roomSkyAssets),
    ]).then((_) {
      for (final l in List.of(_listeners)) {
        l();
      }
    });
  }

  static Future<void> _build(RoomSkyMode mode) async {
    final color = _looks[mode]!.cloud;
    if (color == null) return;
    final shade = Color.lerp(color, _looks[mode]!.sky, 0.35)!;
    final random = math.Random(3 + mode.index * 5);
    for (var index = 0; index < 5; index++) {
      final big = mode == RoomSkyMode.rain || index < 2;
      final cw = (big ? 70 : 38) + random.nextInt(big ? 50 : 22);
      final ch = (big ? 20 : 12) + random.nextInt(big ? 8 : 5);
      final data = Uint8List(cw * ch * 4);
      final blobs = <(double, double, double)>[];
      final count = 5 + random.nextInt(4);
      for (var k = 0; k < count; k++) {
        final r = 3.0 + random.nextDouble() * (ch * 0.42);
        final cx = r + random.nextDouble() * (cw - 2 * r);
        final cy = math.max(ch - r - 1 - random.nextDouble() * 3, r / 1.3 + 1);
        blobs.add((cx, cy, r));
      }
      final mid = ch * 0.42;
      blobs.add((cw * 0.45, math.max(ch - mid - 1, mid / 1.3 + 1), mid));
      bool inside(int x, int y) {
        for (final (cx, cy, r) in blobs) {
          final dx = x + 0.5 - cx;
          final dy = (y + 0.5 - cy) * 1.3;
          if (dx * dx + dy * dy <= r * r) return true;
        }
        return false;
      }

      for (var y = 0; y < ch; y++) {
        for (var x = 0; x < cw; x++) {
          if (!inside(x, y)) continue;
          final paint = inside(x, y + 2) ? color : shade;
          final i = (y * cw + x) * 4;
          data[i] = (paint.r * 255).round();
          data[i + 1] = (paint.g * 255).round();
          data[i + 2] = (paint.b * 255).round();
          data[i + 3] = 255;
        }
      }
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(data, cw, ch, ui.PixelFormat.rgba8888, done.complete);
      _clouds['$mode$index'] = await done.future;
    }
  }
}

class RoomSkyClock {
  final ValueNotifier<double> seconds = ValueNotifier(0);

  void set(Duration elapsed, int rate) {
    final value = (elapsed.inMicroseconds * rate / 1000000).floor() / rate;
    if (value != seconds.value) seconds.value = value;
  }

  void dispose() => seconds.dispose();
}

class _Star {
  const _Star(this.x, this.y, this.level, this.phase, this.speed);

  final int x;
  final int y;
  final int level;
  final double phase;
  final double speed;
}

class _Field {
  _Field(this.picture, this.stars, this.horizon);

  final ui.Picture picture;
  final List<_Star> stars;
  final int horizon;
}

class RoomSkyPainter extends CustomPainter {
  RoomSkyPainter({
    required this.mode,
    required this.clock,
    required this.pixel,
  }) : super(repaint: clock);

  final RoomSkyMode mode;
  final ValueNotifier<double> clock;
  final double pixel;

  static final Paint _nearest = Paint()..filterQuality = FilterQuality.none;
  static final Map<String, _Field> _fields = {};

  void _px(Canvas canvas, num x, num y, Color color, [num w = 1, num h = 1]) {
    canvas.drawRect(
      Rect.fromLTWH(x * pixel, y * pixel, w * pixel, h * pixel),
      Paint()..color = color,
    );
  }

  void _sprite(Canvas canvas, ui.Image image, num x, num y) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(x * pixel, y * pixel, image.width * pixel, image.height * pixel),
      _nearest,
    );
  }

  _Field _field(Size size, int cols, int rows) {
    final key = '$mode|$cols|$rows|$pixel|${RoomArt.has(roomMoon)}';
    final cached = _fields[key];
    if (cached != null) return cached;
    if (_fields.length > 6) _fields.clear();
    final look = _looks[mode]!;
    final horizon = (rows * 0.84).round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & size, Paint()..color = look.sky);

    final moon = Offset((cols * 0.18).roundToDouble(), (rows * 0.1).roundToDouble() + 4);
    if (mode == RoomSkyMode.night) {
      final cx = moon.dx + 7;
      final cy = moon.dy + 8;
      final inner = Color.lerp(look.sky, const Color(0xFFA8A2B9), 0.12)!;
      final outer = Color.lerp(look.sky, const Color(0xFFA8A2B9), 0.055)!;
      for (var y = -16; y <= 16; y++) {
        for (var x = -16; x <= 16; x++) {
          final d = math.sqrt(x * x + y * y);
          if (d > 15.5) continue;
          _px(canvas, cx + x, cy + y, d <= 11.5 ? inner : outer);
        }
      }
      final image = RoomArt.image(roomMoon);
      if (image != null) _sprite(canvas, image, moon.dx, moon.dy);
    }

    final far = Color.lerp(look.haze, look.ground, 0.45)!;
    final farTop = <int>[];
    for (var x = 0; x < cols; x++) {
      final hill = (math.sin(x / 23.0) * 4 + math.sin(x / 9.0 + 1.3) * 1.5).round();
      farTop.add(horizon - 9 + hill);
      _px(canvas, x, horizon - 9 + hill, far, 1, rows);
    }
    final trees = math.Random(23 + mode.index);
    for (var i = 0; i < cols ~/ 24; i++) {
      final x = 3 + trees.nextInt(math.max(1, cols - 6));
      final top = farTop[x];
      final tall = 3 + trees.nextInt(3);
      for (var k = 0; k < tall; k++) {
        final half = k == 0 ? 0 : (k + 1) ~/ 2;
        _px(canvas, x - half, top - tall + k, far, half * 2 + 1, 1);
      }
      _px(canvas, x, top - 1, far, 1, 2);
    }
    for (var x = 0; x < cols; x++) {
      final hill = (math.sin(x / 31.0 + 2.0) * 3 + math.sin(x / 13.0) * 1.2).round();
      final top = horizon + hill;
      _px(canvas, x, top, look.groundEdge);
      _px(canvas, x, top + 1, look.ground, 1, rows);
    }
    final grass = math.Random(17);
    for (var i = 0; i < cols ~/ 4; i++) {
      final x = grass.nextInt(cols);
      final y = horizon + 6 + grass.nextInt(math.max(1, rows - horizon - 6));
      _px(canvas, x, y, look.tuft);
      if (grass.nextBool()) _px(canvas, x + 1, y - 1, look.tuft);
    }

    final stars = <_Star>[];
    if (mode == RoomSkyMode.night) {
      final random = math.Random(9);
      final count = (cols * (horizon - 16) / 150).round();
      final moonBox = Rect.fromLTWH(moon.dx - 10, moon.dy - 10, 34, 36);
      for (var i = 0; i < count; i++) {
        final x = random.nextInt(cols);
        final y = 2 + random.nextInt(math.max(1, horizon - 18));
        final roll = random.nextDouble();
        final phase = random.nextDouble() * 10;
        final speed = 0.4 + random.nextDouble() * 0.8;
        if (moonBox.contains(Offset(x.toDouble(), y.toDouble()))) continue;
        final level = roll < 0.62 ? 0 : (roll < 0.93 ? 1 : 2);
        stars.add(_Star(x, y, level, phase, speed));
      }
    }
    return _fields[key] = _Field(recorder.endRecording(), stars, horizon);
  }

  @override
  void paint(Canvas canvas, Size size) {
    RoomSkyArt.prepare(mode);
    final cols = (size.width / pixel).ceil() + 1;
    final rows = (size.height / pixel).ceil() + 1;
    final field = _field(size, cols, rows);
    final t = clock.value;
    final horizon = field.horizon;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPicture(field.picture);
    if (mode == RoomSkyMode.night) {
      _stars(canvas, field.stars, t);
      _shootingStar(canvas, cols, horizon, t);
      _fireflies(canvas, cols, horizon, t);
    } else {
      _clouds(canvas, cols, horizon, t);
    }
    if (mode == RoomSkyMode.day) _birds(canvas, cols, rows, t);
    if (mode == RoomSkyMode.rain) _rain(canvas, cols, horizon, t);
    canvas.restore();
  }

  void _stars(Canvas canvas, List<_Star> stars, double t) {
    const dim = Color(0xFF6E6787);
    const mid = Color(0xFF948DAA);
    const bright = Color(0xFFD9D4E8);
    const arm = Color(0xFF7D7697);
    for (final star in stars) {
      final wave = math.sin(t * star.speed * 2 + star.phase);
      switch (star.level) {
        case 0:
          if (wave < -0.75) continue;
          _px(canvas, star.x, star.y, dim);
        case 1:
          _px(canvas, star.x, star.y, wave > 0.6 ? bright : mid);
        default:
          _px(canvas, star.x, star.y, bright);
          if (wave > -0.3) {
            _px(canvas, star.x - 1, star.y, arm);
            _px(canvas, star.x + 1, star.y, arm);
            _px(canvas, star.x, star.y - 1, arm);
            _px(canvas, star.x, star.y + 1, arm);
          }
      }
    }
  }

  void _shootingStar(Canvas canvas, int cols, int horizon, double t) {
    const period = 17.0;
    const life = 0.9;
    final cycle = (t / period).floor();
    final local = t - cycle * period;
    if (cycle == 0 || local > life) return;
    final random = math.Random(cycle * 31 + 7);
    final x0 = cols * 0.35 + random.nextDouble() * cols * 0.6;
    final y0 = 4 + random.nextDouble() * (horizon * 0.3);
    final progress = local / life;
    final travel = progress * 46;
    final headX = (x0 - travel).round();
    final headY = (y0 + travel * 0.5).round();
    final fade = progress < 0.75 ? 1.0 : (1 - progress) / 0.25;
    for (var k = 0; k < 9; k++) {
      final alpha = ((1 - k / 9) * fade * 255).round().clamp(0, 255);
      if (alpha <= 0) continue;
      final color = k == 0
          ? Color.fromARGB(alpha, 0xF4, 0xF1, 0xFF)
          : Color.fromARGB(alpha, 0xBF, 0xB8, 0xDA);
      _px(canvas, headX + k, headY - k ~/ 2, color);
    }
  }

  void _clouds(Canvas canvas, int cols, int horizon, double t) {
    final count = mode == RoomSkyMode.rain ? 8 : 6;
    for (var i = 0; i < count; i++) {
      final image = RoomSkyArt.cloud(mode, i % 5);
      if (image == null) continue;
      final random = math.Random(41 + i * 13);
      final speed = (mode == RoomSkyMode.rain ? 1.6 : 0.9) + random.nextDouble() * 1.4;
      final span = cols + image.width + 30;
      final cx = (random.nextDouble() * span + t * speed) % span - image.width - 15;
      final band = mode == RoomSkyMode.rain ? 0.42 : 0.62;
      final cy = (horizon - 24) * (i / math.max(1, count - 1)) * band + random.nextInt(8) - 4;
      _sprite(canvas, image, cx.floor(), cy.floor());
    }
  }

  static const List<List<String>> _bird = [
    ['#...#', '.#.#.', '..#..'],
    ['.....', '##.##', '..#..'],
  ];

  void _birds(Canvas canvas, int cols, int rows, double t) {
    const period = 26.0;
    final cycle = (t / period).floor();
    final local = t - cycle * period;
    final random = math.Random(cycle * 17 + 3);
    final speed = 11 + random.nextDouble() * 5;
    final travel = local * speed;
    if (travel > cols + 40) return;
    final y0 = rows * (0.12 + random.nextDouble() * 0.16);
    final flock = 2 + random.nextInt(3);
    const color = Color(0xFF4C4E63);
    for (var b = 0; b < flock; b++) {
      final x = (cols + 6 + b * 7 - travel).round();
      final y = (y0 + (b.isOdd ? 3 : 0) + b + math.sin(t * 1.3 + b) * 1.2).round();
      final frame = _bird[((t * 4).floor() + b) % 2];
      for (var r = 0; r < frame.length; r++) {
        for (var c = 0; c < frame[r].length; c++) {
          if (frame[r][c] == '#') _px(canvas, x + c, y + r, color);
        }
      }
    }
  }

  void _fireflies(Canvas canvas, int cols, int horizon, double t) {
    final random = math.Random(77);
    final count = math.max(4, cols ~/ 22);
    for (var i = 0; i < count; i++) {
      final baseX = random.nextDouble() * cols;
      final baseY = horizon - 10 + random.nextDouble() * 18;
      final phase = random.nextDouble() * 20;
      final speed = 0.3 + random.nextDouble() * 0.4;
      final glow = math.sin(t * 1.1 + phase);
      if (glow < 0.1) continue;
      final x = (baseX + math.sin(t * speed + phase) * 6).round();
      final y = (baseY + math.cos(t * speed * 1.3 + phase) * 3).round();
      final alpha = (glow * 255).round().clamp(0, 255);
      _px(canvas, x, y, Color.fromARGB(alpha, 0xF6, 0xE7, 0x8C));
      if (glow > 0.75) {
        final halo = Color.fromARGB((alpha * 0.35).round(), 0xF6, 0xE7, 0x8C);
        _px(canvas, x - 1, y, halo);
        _px(canvas, x + 1, y, halo);
        _px(canvas, x, y - 1, halo);
        _px(canvas, x, y + 1, halo);
      }
    }
  }

  void _rain(Canvas canvas, int cols, int horizon, double t) {
    final random = math.Random(5);
    for (final (count, length, speed, ground, color, splash) in [
      (150, 2, 75.0, horizon + 3, const Color(0x66B5B8CE), null),
      (110, 4, 135.0, horizon + 9, const Color(0xB3C9CCDF), const Color(0xCC9599AD)),
    ]) {
      final fall = ground + 12;
      for (var i = 0; i < count; i++) {
        final x0 = random.nextDouble() * (cols + 30);
        final offset = random.nextDouble() * fall;
        final depth = random.nextInt(6);
        final travel = (offset + t * speed) % fall;
        final top = travel - length;
        final floor = ground - depth;
        final x = (x0 - travel * 0.18).round();
        if (top + length < floor) {
          _px(canvas, x, top.round(), color, 1, length);
          continue;
        }
        if (splash == null) continue;
        final step = ((top + length - floor) / (fall - floor + length) * 4).floor();
        if (step > 2) continue;
        final spread = step + 1;
        final lift = step == 0 ? 1 : 2;
        _px(canvas, x - spread, floor - lift, splash);
        _px(canvas, x + spread, floor - lift, splash);
        if (step == 0) _px(canvas, x, floor - 2, splash);
      }
    }
  }

  @override
  bool shouldRepaint(RoomSkyPainter old) => old.mode != mode || old.pixel != pixel;
}
