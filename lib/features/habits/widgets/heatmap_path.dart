import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

const heatmapPathGap = 6.0;

bool heatmapPathOn(BuildContext context) =>
    context.watch<SettingsController>().heatmapPath;

Color heatmapPathColor(BuildContext context, Color habit) => Color.alphaBlend(
      habit.withValues(alpha: 0.55),
      context.colors.surfaceContainerHighest,
    );

Widget withHeatmapPath({
  required bool on,
  required int columns,
  required int rows,
  required double cell,
  required double gap,
  required Color? Function(int column, int row) inkFor,
  required Widget child,
  bool byRows = false,
  double top = 0,
}) {
  if (!on) return child;
  return Builder(
    builder: (context) => CustomPaint(
    painter: _HeatmapPathPainter(
      rtl: Directionality.of(context) == TextDirection.rtl,
      columns: columns,
      rows: rows,
      cell: cell,
      gap: gap,
      top: top,
      byRows: byRows,
      inkFor: inkFor,
    ),
    child: child,
    ),
  );
}

class _HeatmapPathPainter extends CustomPainter {
  const _HeatmapPathPainter({
    required this.rtl,
    required this.columns,
    required this.rows,
    required this.cell,
    required this.gap,
    required this.top,
    required this.byRows,
    required this.inkFor,
  });

  final bool rtl;
  final int columns;
  final int rows;
  final double cell;
  final double gap;
  final double top;
  final bool byRows;
  final Color? Function(int column, int row) inkFor;

  List<(int, int, Color)> get _days {
    final days = <(int, int, Color)>[];
    final outer = byRows ? rows : columns;
    final inner = byRows ? columns : rows;
    for (var a = 0; a < outer; a++) {
      for (var b = 0; b < inner; b++) {
        final column = byRows ? b : a;
        final row = byRows ? a : b;
        final ink = inkFor(column, row);
        if (ink != null) days.add((column, row, ink));
      }
    }
    return days;
  }

  Offset _centre(int column, int row) {
    final step = cell + gap;
    return Offset(column * step + cell / 2, top + row * step + cell / 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final days = _days;
    final half = cell / 2;
    final lane = half + gap / 2;

    for (var i = 0; i < days.length - 1; i++) {
      final (fromColumn, fromRow, fromInk) = days[i];
      final (toColumn, toRow, toInk) = days[i + 1];
      final from = _centre(fromColumn, fromRow);
      final to = _centre(toColumn, toRow);
      final sameLine = byRows ? fromRow == toRow : fromColumn == toColumn;
      final step = byRows
          ? (sameLine ? toColumn - fromColumn : toRow - fromRow)
          : (sameLine ? toRow - fromRow : toColumn - fromColumn);
      if (step != 1) continue;

      if (sameLine) {
        final stepX = (to.dx - from.dx).sign * half;
        final stepY = (to.dy - from.dy).sign * half;
        final edgeFrom = Offset(from.dx + stepX, from.dy + stepY);
        final edgeTo = Offset(to.dx - stepX, to.dy - stepY);
        final middle = Offset(
          (edgeFrom.dx + edgeTo.dx) / 2,
          (edgeFrom.dy + edgeTo.dy) / 2,
        );
        canvas.drawLine(edgeFrom, middle, _pathPaint(fromInk));
        canvas.drawLine(middle, edgeTo, _pathPaint(toInk));
        continue;
      }

      final exit = byRows
          ? Offset(from.dx, from.dy + half)
          : Offset(from.dx + half, from.dy);
      final turn = byRows
          ? Offset(from.dx, from.dy + lane)
          : Offset(from.dx + lane, from.dy);
      final back = byRows
          ? Offset(to.dx, from.dy + lane)
          : Offset(from.dx + lane, to.dy);
      final entry = byRows
          ? Offset(to.dx, to.dy - half)
          : Offset(to.dx - half, to.dy);
      final middle = Offset(
        (turn.dx + back.dx) / 2,
        (turn.dy + back.dy) / 2,
      );
      canvas.drawPath(
        Path()
          ..moveTo(exit.dx, exit.dy)
          ..lineTo(turn.dx, turn.dy)
          ..lineTo(middle.dx, middle.dy),
        _bendPaint(fromInk),
      );
      canvas.drawPath(
        Path()
          ..moveTo(middle.dx, middle.dy)
          ..lineTo(back.dx, back.dy)
          ..lineTo(entry.dx, entry.dy),
        _bendPaint(toInk),
      );
    }
  }

  @override
  bool shouldRepaint(_HeatmapPathPainter old) =>
      old.rtl != rtl ||
      old.columns != columns ||
      old.rows != rows ||
      old.cell != cell ||
      old.gap != gap ||
      old.top != top ||
      old.byRows != byRows ||
      old.inkFor != inkFor;
}

Paint _pathPaint(Color color) => Paint()
  ..color = color
  ..strokeWidth = 3;

Paint _bendPaint(Color color) => _pathPaint(color)
  ..style = PaintingStyle.stroke
  ..strokeJoin = StrokeJoin.round;
