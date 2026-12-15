import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_shapes.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/express/express_type.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/date_labels.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/widgets/timeline_week_strip.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

class TodayWeekStrip extends StatefulWidget {
  const TodayWeekStrip({
    super.key,
    required this.habits,
    required this.onSelected,
  });

  final List<Habit> habits;
  final ValueChanged<DateTime> onSelected;

  @override
  State<TodayWeekStrip> createState() => _TodayWeekStripState();
}

class _TodayWeekStripState extends State<TodayWeekStrip> {
  int _back = 0;
  double _dir = 1;

  DateTime get _earliest => widget.habits.isEmpty
      ? AppClock.today()
      : widget.habits
          .map((habit) => habit.startedAt)
          .reduce((a, b) => a.isBefore(b) ? a : b);

  void _swipe(DragEndDetails details, DateTime first) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < 200) return;
    _dir = velocity > 0 ? 1 : -1;
    final rtl = Directionality.of(context) == ui.TextDirection.rtl;
    final older = rtl ? velocity < 0 : velocity > 0;
    if (older) {
      if (first.addDays(-1).isBefore(_earliest)) return;
      setState(() => _back++);
    } else if (_back > 0) {
      setState(() => _back--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final today = AppClock.today();
    final first = today.startOfWeek(settings.weekStart).addDays(-7 * _back);
    final tallies = TimelineWeekStrip.tallies(widget.habits, first);
    final locale = Localizations.localeOf(context);
    final labels = WeekdayLabels.shortFrom(locale.languageCode, first.weekday);
    final scheme = context.colors;
    final accent = settings.isMinimalStyle ? scheme.onSurface : scheme.primary;
    final ink = settings.isMinimalStyle ? scheme.surface : scheme.onPrimary;
    final express = settings.isExpressStyle;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) => _swipe(details, first),
      child: Padding(
        padding: EdgeInsets.only(bottom: settings.isMinimalStyle ? 6 : 12),
        child: _ExpressFrame(
          express: express,
          child: ClipRect(
          child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final incoming = child.key == ValueKey(_back);
            return SlideTransition(
              position: Tween(
                begin: Offset(incoming ? -_dir : _dir, 0),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            );
          },
          child: Row(
            key: ValueKey(_back),
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _Day(
                    day: first.addDays(i),
                    label: labels[i].replaceAll('.', ''),
                    done: tallies[i].done,
                    due: tallies[i].due,
                    today: today,
                    accent: accent,
                    ink: ink,
                    express: express,
                    onTap: widget.onSelected,
                  ),
                ),
            ],
          ),
          ),
          ),
        ),
      ),
    );
  }
}

class _ExpressFrame extends StatelessWidget {
  const _ExpressFrame({required this.express, required this.child});

  final bool express;
  final Widget child;

  @override
  Widget build(BuildContext context) => express
      ? ExpressCard(
          radius: 28,
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
          child: child,
        )
      : child;
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.label,
    required this.done,
    required this.due,
    required this.today,
    required this.accent,
    required this.ink,
    required this.express,
    required this.onTap,
  });

  final DateTime day;
  final String label;
  final int done;
  final int due;
  final DateTime today;
  final Color accent;
  final Color ink;
  final bool express;
  final ValueChanged<DateTime> onTap;

  Widget _expressDay(BuildContext context, bool isToday, bool complete, double ratio) {
    final scheme = context.colors;
    final number = Text(
      '${day.day}',
      style: ExpressType.headline.at(
        15,
        weight: isToday || complete ? 800 : 600,
        color: complete
            ? ink
            : isToday
                ? accent
                : due > 0
                    ? scheme.onSurface
                    : context.tokens.muted,
      ),
    );
    if (complete || isToday) {
      return ExpressBlob(
        size: 40,
        shape: complete ? ExpressShape.flower : ExpressShape.cookie,
        color: complete ? accent : accent.withValues(alpha: 0.16 + ratio * 0.3),
        child: Center(child: number),
      );
    }
    return SizedBox(
      width: 40,
      height: 40,
      child: CustomPaint(
        painter: _RingPainter(
          ratio: ratio,
          complete: false,
          accent: accent,
          track: scheme.onSurface.withValues(alpha: 0.10),
          outline: Colors.transparent,
        ),
        child: Center(child: number),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final muted = context.tokens.muted;
    final future = day.isAfter(today);
    final isToday = day.isSameDay(today);
    final complete = due > 0 && done >= due;
    final ratio = due == 0 ? 0.0 : (done / due).clamp(0.0, 1.0);
    final locale = Localizations.localeOf(context).toString();
    final name = DateFormat.MMMMEEEEd(locale).format(day);

    return Semantics(
      button: !future,
      label: due == 0 ? name : '$name, $done/$due',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: future ? null : () => onTap(day),
        child: Opacity(
          opacity: future ? 0.4 : 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                style: express
                    ? ExpressType.body.at(
                        11.5,
                        weight: isToday ? 800 : 600,
                        color: isToday ? accent : muted,
                      )
                    : TextStyle(
                        fontSize: 11.5,
                        fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                        color: isToday ? scheme.onSurface : muted,
                      ),
              ),
              const SizedBox(height: 6),
              if (express)
                _expressDay(context, isToday, complete, ratio)
              else
              SizedBox(
                width: 38,
                height: 38,
                child: CustomPaint(
                  painter: _RingPainter(
                    ratio: ratio,
                    complete: complete,
                    accent: accent,
                    track: scheme.onSurface.withValues(alpha: 0.12),
                    outline: isToday ? accent : Colors.transparent,
                  ),
                  child: Center(
                    child: Text(
                            '${day.day}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isToday || complete
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: complete
                                  ? ink
                                  : isToday || due > 0
                                      ? scheme.onSurface
                                      : muted,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.ratio,
    required this.complete,
    required this.accent,
    required this.track,
    required this.outline,
  });

  final double ratio;
  final bool complete;
  final Color accent;
  final Color track;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    if (complete) {
      canvas.drawCircle(center, radius, Paint()..color = accent);
      return;
    }
    const stroke = 3.2;
    final rect = Rect.fromCircle(center: center, radius: radius - 2.5);
    if (outline.a > 0) {
      canvas.drawCircle(
        center,
        radius - 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = outline.withValues(alpha: 0.5),
      );
    }
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (ratio > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * ratio,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = stroke
          ..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.ratio != ratio ||
      old.complete != complete ||
      old.accent != accent ||
      old.track != track ||
      old.outline != outline;
}
