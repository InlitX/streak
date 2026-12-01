import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:streak/features/room/data/room_catalog.dart';
import 'package:streak/features/room/data/room_item.dart';

class RoomArt {
  RoomArt._();

  static final Map<String, ui.Image> _images = {};
  static final Map<String, ByteData> _pixels = {};
  static final Map<String, Future<void>> _loading = {};

  static ui.Image? image(String path) => _images[path];

  static bool has(String path) => _images.containsKey(path);

  static Future<void> load(String path) => _loading[path] ??= _read(path);

  static Future<void> loadAll(Iterable<String> paths) =>
      Future.wait(paths.map(load));

  static bool hasAll(Iterable<String> paths) => paths.every(has);

  static Future<void> loadFile(String path) =>
      _loading[path] ??= _read(path, file: true);

  static Future<void> _read(String path, {bool file = false}) async {
    final Uint8List bytes;
    if (file) {
      final source = File(path);
      if (!source.existsSync()) return;
      bytes = await source.readAsBytes();
    } else {
      bytes = (await rootBundle.load(path)).buffer.asUint8List();
    }
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: file || path.endsWith('.jpg') ? 480 : null,
    );
    final frame = await codec.getNextFrame();
    final pixels = await frame.image.toByteData();
    _images[path] = frame.image;
    if (pixels != null && path.endsWith('.png')) _pixels[path] = pixels;
  }

  static final Map<String, ui.Image> _toned = {};
  static final Map<String, Future<void>> _toneJobs = {};

  static ui.Image? toned(String path, bool night) => _toned['${night ? 'n' : 'd'}$path'];

  static bool toneReady(Iterable<String> paths, bool night) {
    var ready = true;
    for (final path in paths) {
      final key = '${night ? 'n' : 'd'}$path';
      if (_toned.containsKey(key)) continue;
      ready = false;
      final source = _images[path];
      if (source != null && !_toneJobs.containsKey(key)) {
        _toneJobs[key] = _tone(key, source, night);
      }
    }
    return ready;
  }

  static Future<void> prepareTone(Iterable<String> paths, bool night) async {
    final list = paths.toList();
    toneReady(list, night);
    await Future.wait([
      for (final path in list)
        if (_toneJobs['${night ? 'n' : 'd'}$path'] case final job?) job,
    ]);
  }

  static Uint8List _curve(double k, double gamma, [double floor = 0]) => Uint8List.fromList([
        for (var x = 0; x < 256; x++)
          math.max(k * 255 * math.pow(x / 255, gamma), floor * x).round().clamp(0, 255),
      ]);

  static final List<Uint8List> _nightCurves = [
    _curve(0.86, 1.6, 0.58),
    _curve(0.84, 1.6, 0.55),
    _curve(0.82, 1.6, 0.55),
  ];

  static final List<Uint8List> _dayCurves = [
    _curve(1.03, 1.12),
    _curve(1.03, 1.12),
    _curve(1.03, 1.12),
  ];

  static Future<void> _tone(String key, ui.Image source, bool night) async {
    final data = await source.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (data == null) return;
    final luts = night ? _nightCurves : _dayCurves;
    final bytes = Uint8List.fromList(data.buffer.asUint8List());
    for (var i = 0; i < bytes.length; i += 4) {
      if (bytes[i + 3] == 0) continue;
      bytes[i] = luts[0][bytes[i]];
      bytes[i + 1] = luts[1][bytes[i + 1]];
      bytes[i + 2] = luts[2][bytes[i + 2]];
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(bytes, source.width, source.height, ui.PixelFormat.rgba8888, done.complete);
    _toned[key] = await done.future;
  }

  static final Map<String, List<(int, int)>> _columns = {};

  static List<(int, int)>? columns(RoomLook look) {
    final key = '${look.asset}|${look.flip}';
    final cached = _columns[key];
    if (cached != null) return cached;
    final image = _images[look.path];
    final pixels = _pixels[look.path];
    if (image == null || pixels == null) return null;
    final out = <(int, int)>[];
    for (var c = 0; c < look.w; c++) {
      final x = look.flip ? look.w - 1 - c : c;
      var top = -1;
      var bottom = -1;
      for (var y = 0; y < look.h; y++) {
        for (var f = 0; f < look.frames; f++) {
          final px = f * look.w + x;
          if (pixels.getUint8((y * image.width + px) * 4 + 3) > 0) {
            if (top < 0) top = y;
            bottom = y;
            break;
          }
        }
      }
      out.add((top, bottom));
    }
    return _columns[key] = out;
  }

  static bool solid(String path, int x, int y) {
    final image = _images[path];
    final pixels = _pixels[path];
    if (image == null || pixels == null) return false;
    if (x < 0 || y < 0 || x >= image.width || y >= image.height) return false;
    return pixels.getUint8((y * image.width + x) * 4 + 3) > 0;
  }

  static const String defaultPhoto = 'assets/backgrounds/forest_cabin.jpg';

  static String wall(int index) => 'assets/room/room/wall_$index.png';

  static String wallFront(int index) => 'assets/room/room/wallx_$index.png';

  static String floor(int index) => 'assets/room/room/floor_$index.png';

  static const String skyDay = 'assets/room/room/sky_day.png';
  static const String skyNight = 'assets/room/room/sky_night.png';
  static const String rain = 'assets/room/room/rain.png';
  static const String filterNight = 'assets/room/room/filter_night.png';
  static const String filterRain = 'assets/room/room/filter_rain.png';
  static const String glowRound = 'assets/room/room/glow_round.png';
  static const String glowCone = 'assets/room/room/glow_cone.png';

  static List<String> get scene => [
        skyDay,
        skyNight,
        rain,
        filterNight,
        filterRain,
        glowRound,
        glowCone,
      ];

  static List<String> get shop => [
        for (final item in roomItems)
          for (final look in item.looks) look.path,
        ...styles,
        ...scene,
      ];

  static List<String> get styles => [
        for (var i = 0; i < roomWalls; i++) ...[wall(i), wallFront(i)],
        for (var i = 0; i < roomFloors; i++) floor(i),
      ];
}
