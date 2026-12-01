import 'package:flutter/foundation.dart';
import 'package:streak/features/room/data/room_anchor.dart';

enum RoomCategory {
  beds,
  seating,
  tables,
  storage,
  tech,
  lights,
  plants,
  decor,
  rugs,
  frames,
  clocks,
  pets,
}

enum RoomKind {
  floor,
  surface,
  bench,
  lamp,
  pet,
  small,
  glow,
  rug,
  wall,
  photo,
  clock,
  curtain,
  cloth;

  bool get onWall => this == wall || this == photo || this == clock;

  bool get isSmall => this == small || this == glow || this == cloth;

  bool get isSolid =>
      this == floor ||
      this == surface ||
      this == bench ||
      this == lamp ||
      this == pet;
}

@immutable
class RoomLook {
  const RoomLook(
    this.asset,
    this.w,
    this.h,
    this.bx,
    this.by,
    this.a,
    this.b,
    this.leftLow,
    this.rightLow, {
    this.lift = 0,
    this.flip = false,
    this.frames = 1,
  });

  final String asset;
  final int w;
  final int h;
  final double bx;
  final int by;
  final int a;
  final int b;
  final int leftLow;
  final int rightLow;
  final int lift;
  final bool flip;
  final int frames;

  String get path => 'assets/room/$asset';

  bool get anchored => roomAnchors.containsKey('$asset|${flip ? 1 : 0}');

  (double, double) get anchor =>
      roomAnchors['$asset|${flip ? 1 : 0}'] ?? (bx, by.toDouble());

  (double, double) get wallAnchor =>
      roomAnchors['$asset|${flip ? 1 : 0}'] ?? (0, leftLow.toDouble());

  bool get leftWall => leftLow > rightLow;

  int get length => (w / 6).round();
}

@immutable
class RoomItem {
  const RoomItem(
    this.id,
    this.model,
    this.category,
    this.price,
    this.kind,
    this.looks,
  );

  final String id;
  final String model;
  final RoomCategory category;
  final int price;
  final RoomKind kind;
  final List<RoomLook> looks;
}
