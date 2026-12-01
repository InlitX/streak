import 'dart:async';

import 'package:flutter/material.dart';
import 'package:streak/features/room/data/room_art.dart';
import 'package:streak/features/room/data/room_item.dart';
import 'package:streak/features/room/data/room_layout.dart';
import 'package:streak/features/room/widgets/room_painter.dart';
import 'package:streak/features/room/widgets/room_sky.dart';
import 'package:streak/services/desktop_window.dart';

class RoomTicker {
  RoomTicker() {
    _timer = Timer.periodic(
      const Duration(milliseconds: 125),
      (_) {
        if (!DesktopWindow.away.value) tick.value++;
      },
    );
  }

  final ValueNotifier<int> tick = ValueNotifier(0);
  late final Timer _timer;

  void dispose() {
    _timer.cancel();
    tick.dispose();
  }
}

Future<void> loadRoomArt(RoomLayout layout, int wall, int floor) async {
  await _loadRoomArt(layout, wall, floor);
  final paths = [
    RoomArt.floor(floor),
    RoomArt.wall(wall),
    RoomArt.wallFront(wall),
    RoomArt.skyDay,
    RoomArt.skyNight,
    for (final item in layout.items) item.art.path,
  ];
  await RoomArt.prepareTone(paths, false);
  unawaited(RoomArt.prepareTone(paths, true));
}

Future<void> _loadRoomArt(RoomLayout layout, int wall, int floor) =>
    RoomArt.loadAll([
      ...RoomArt.scene,
      ...roomSkyAssets,
      RoomArt.wall(wall),
      RoomArt.wallFront(wall),
      RoomArt.floor(floor),
      for (final item in layout.items) ...[
        item.art.path,
        if (item.kind == RoomKind.photo)
          item.art.path.replaceFirst('.png', '_mask.png'),
      ],
    ]);

class RoomCanvas extends StatelessWidget {
  const RoomCanvas({
    super.key,
    required this.scene,
    required this.tick,
    this.photos = const {},
    this.onTap,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
  });

  final RoomScene scene;
  final ValueNotifier<int> tick;
  final Map<String, String> photos;
  final ValueChanged<Offset>? onTap;
  final ValueChanged<Offset>? onDragStart;
  final ValueChanged<Offset>? onDragUpdate;
  final VoidCallback? onDragEnd;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final ratio = MediaQuery.devicePixelRatioOf(context);
        final fit = (box.maxWidth / roomWidth)
            .clamp(0.0, box.maxHeight.isFinite ? box.maxHeight / roomHeight : 99.0);
        final physical = (fit * ratio).floorToDouble().clamp(1.0, 99.0);
        final scale = physical / ratio;
        Offset room(Offset local) => local / scale;
        final drag = onDragStart != null;
        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: onTap == null ? null : (d) => onTap!(room(d.localPosition)),
            onPanStart: drag ? (d) => onDragStart!(room(d.localPosition)) : null,
            onPanUpdate:
                drag ? (d) => onDragUpdate?.call(room(d.localPosition)) : null,
            onPanEnd: drag ? (_) => onDragEnd?.call() : null,
            onPanCancel: drag ? () => onDragEnd?.call() : null,
            child: CustomPaint(
              size: Size(roomWidth * scale, roomHeight * scale),
              painter: RoomPainter(scene: scene, tick: tick, photos: photos),
            ),
          ),
        );
      },
    );
  }
}

class RoomSprite extends StatelessWidget {
  const RoomSprite({super.key, required this.look, this.size = 64, this.fill = false});

  final RoomLook look;
  final double size;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SpritePainter(look, fill)),
    );
  }
}

class _SpritePainter extends CustomPainter {
  _SpritePainter(this.look, this.fill);

  final RoomLook look;
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    final image = RoomArt.image(look.path);
    if (image == null) return;
    final w = look.w.toDouble();
    final h = look.h.toDouble();
    final scale = (size.width / w).clamp(0.0, size.height / h);
    final pixel = fill || scale < 1 ? scale : scale.floorToDouble();
    final dw = w * pixel;
    final dh = h * pixel;
    final left = (size.width - dw) / 2;
    final top = (size.height - dh) / 2;
    canvas.save();
    if (look.flip) {
      canvas.translate(left + dw, top);
      canvas.scale(-1, 1);
    } else {
      canvas.translate(left, top);
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, w, h),
      Rect.fromLTWH(0, 0, dw, dh),
      Paint()..filterQuality = FilterQuality.none,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpritePainter old) => old.look != look || old.fill != fill;
}
