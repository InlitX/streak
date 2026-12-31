import 'dart:io';

import 'package:flutter/material.dart';
import 'package:streak/core/icons/habit_icons.dart';
import 'package:streak/core/widgets/cover_image.dart';

const bareGlyphShadows = [
  Shadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 1)),
];

class HabitGlyph extends StatelessWidget {
  const HabitGlyph({
    super.key,
    required this.glyph,
    required this.size,
    this.color,
    this.shadows,
    this.photo = '',
    this.fill,
    this.frame,
  });

  final String glyph;
  final double size;
  final Color? color;
  final List<Shadow>? shadows;
  final String photo;
  final double? fill;
  final ShapeBorder? frame;

  @override
  Widget build(BuildContext context) {
    if (CoverImage.exists(photo)) return _photo(context);
    return _drawn();
  }

  Widget _photo(BuildContext context) {
    final side = fill ?? size;
    return SizedBox(
      width: size,
      height: size,
      child: OverflowBox(
        minWidth: side,
        maxWidth: side,
        minHeight: side,
        maxHeight: side,
        child: ClipPath(
          clipper: ShapeBorderClipper(
            shape: frame ??
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(side * 0.28),
                ),
          ),
          child: Image.file(
            File(photo),
            fit: BoxFit.cover,
            cacheWidth: (side * MediaQuery.devicePixelRatioOf(context)).round(),
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => Center(child: _drawn()),
          ),
        ),
      ),
    );
  }

  Widget _drawn() {
    if (HabitIcons.isIcon(glyph)) {
      return Icon(HabitIcons.resolve(glyph), size: size, color: color, shadows: shadows);
    }

    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Text(
          glyph,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: size * 0.8, height: 1.0, shadows: shadows),
        ),
      ),
    );
  }
}
