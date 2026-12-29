import 'package:flutter/material.dart';
import 'package:streak/core/icons/habit_icons.dart';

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
  });

  final String glyph;
  final double size;
  final Color? color;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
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
