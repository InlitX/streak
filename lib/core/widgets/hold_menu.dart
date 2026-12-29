import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/routing/back_handlers.dart';
import 'package:streak/core/widgets/sheet_type.dart';

class HoldMenuAction {
  const HoldMenuAction({
    required this.icon,
    required this.label,
    required this.onSelected,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onSelected;
  final bool danger;
}

typedef HoldPreviewBuilder = Widget Function(BuildContext context, bool lifted);

class HoldMenu extends StatefulWidget {
  const HoldMenu({
    super.key,
    required this.actions,
    required this.preview,
    required this.child,
  });

  final List<HoldMenuAction> actions;
  final HoldPreviewBuilder preview;
  final Widget child;

  static HoldMenuState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<HoldMenuState>();

  @override
  State<HoldMenu> createState() => HoldMenuState();
}

class HoldMenuState extends State<HoldMenu>
    with SingleTickerProviderStateMixin {
  static const _button = 56.0;
  static const _reach = 46.0;
  static const _edge = 14.0;
  static const _caption = 112.0;

  late final AnimationController _motion;
  late final Animation<double> _fade = CurvedAnimation(
    parent: _motion,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );
  late final Animation<double> _lift = CurvedAnimation(
    parent: _motion,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  late final List<Animation<double>> _steps = [
    for (var i = 0; i < widget.actions.length; i++)
      CurvedAnimation(
        parent: _motion,
        curve: Interval(
          0.08 + 0.1 * i,
          math.min(1, 0.62 + 0.1 * i),
          curve: Curves.easeOutBack,
        ),
        reverseCurve: Curves.easeInCubic,
      ),
  ];

  final _hovered = ValueNotifier<int?>(null);
  OverlayEntry? _entry;
  Rect _anchor = Rect.zero;
  Offset _origin = Offset.zero;
  List<Offset> _spots = const [];
  Offset _away = const Offset(0, 1);
  double _tilt = 0;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      reverseDuration: const Duration(milliseconds: 200),
    );
  }

  @override
  void dispose() {
    if (_entry != null) {
      BackHandlers.remove(_backOut);
      _entry!.remove();
    }
    _hovered.dispose();
    _motion.dispose();
    super.dispose();
  }

  bool _backOut() {
    if (_entry == null) return false;
    _close(null);
    return true;
  }

  void _measure(Offset? finger) {
    final box = context.findRenderObject()! as RenderBox;
    _anchor = box.localToGlobal(Offset.zero) & box.size;
    final media = MediaQuery.of(context);
    final screen = Offset.zero & media.size;
    _origin = finger ?? _anchor.center;
    _tilt = _origin.dx < screen.width / 2 ? -0.03 : 0.03;

    final count = widget.actions.length;
    final span = _button + 12;
    final room = _button + _edge * 2;
    final spaceLeft = _anchor.left;
    final spaceRight = screen.width - _anchor.right;
    final mid = (count - 1) / 2;
    List<Offset> spots;
    if (math.max(spaceLeft, spaceRight) >= room + _caption) {
      final right = spaceRight >= spaceLeft;
      _away = Offset(right ? 1 : -1, 0);
      final x = right
          ? _anchor.right + _edge + _button / 2
          : _anchor.left - _edge - _button / 2;
      spots = [
        for (var i = 0; i < count; i++)
          Offset(
            x + (right ? -1 : 1) * (i - mid) * (i - mid) * 7,
            _origin.dy + (i - mid) * span,
          ),
      ];
    } else {
      final above = _anchor.top - media.padding.top > room + 80;
      _away = Offset(0, above ? -1 : 1);
      final y = above
          ? _anchor.top - _edge - _button / 2
          : _anchor.bottom + _edge + _button / 2;
      final gap = math.min(span + 6, (screen.width - _button - _edge * 2) / math.max(1, count - 1));
      spots = [
        for (var i = 0; i < count; i++)
          Offset(
            _origin.dx + (i - mid) * gap,
            y + (above ? 1 : -1) * (i - mid) * (i - mid) * 7,
          ),
      ];
    }

    final half = _button / 2 + _edge;
    final left = half;
    final right = screen.width - half;
    final top = media.padding.top + half + 44;
    final bottom = screen.height - media.padding.bottom - half - 44;
    var dx = 0.0;
    var dy = 0.0;
    for (final spot in spots) {
      if (spot.dx < left) dx = math.max(dx, left - spot.dx);
      if (spot.dx > right) dx = math.min(dx, right - spot.dx);
      if (spot.dy < top) dy = math.max(dy, top - spot.dy);
      if (spot.dy > bottom) dy = math.min(dy, bottom - spot.dy);
    }
    spots = [for (final spot in spots) spot + Offset(dx, dy)];
    _spots = spots;
  }

  void open([Offset? finger]) {
    if (_entry != null) return;
    _measure(finger);
    _hovered.value = null;
    final entry = OverlayEntry(builder: _build);
    _entry = entry;
    Overlay.of(context).insert(entry);
    BackHandlers.add(_backOut);
    _motion.forward(from: 0);
    setState(() {});
  }

  Future<void> _close(int? picked) async {
    final entry = _entry;
    if (entry == null) return;
    _entry = null;
    BackHandlers.remove(_backOut);
    if (picked != null) _hovered.value = picked;
    await _motion.reverse();
    entry.remove();
    if (!mounted) return;
    setState(() {});
    if (picked != null) widget.actions[picked].onSelected();
  }

  void _slide(Offset finger) {
    int? nearest;
    var best = _reach;
    for (final (index, spot) in _spots.indexed) {
      final distance = (spot - finger).distance;
      if (distance < best) {
        best = distance;
        nearest = index;
      }
    }
    _hovered.value = nearest;
  }

  TextStyle _fit(BuildContext context, double width, double size) {
    final labels = [for (final action in widget.actions) action.label];
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    var style = sheetOptionStyle(context, size: size)
        .copyWith(height: 1.15);
    while (style.fontSize! > 9.5) {
      final fits = labels.every((label) {
        final whole = TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: direction,
          textScaler: scaler,
          maxLines: 2,
        )..layout(maxWidth: width);
        final over = whole.didExceedMaxLines;
        whole.dispose();
        return !over &&
            label.split(RegExp(r'\s+')).every((word) {
              final one = TextPainter(
                text: TextSpan(text: word, style: style),
                textDirection: direction,
                textScaler: scaler,
                maxLines: 1,
              )..layout();
              final wide = one.width;
              one.dispose();
              return wide <= width;
            });
      });
      if (fits) break;
      style = style.copyWith(fontSize: style.fontSize! - 0.5);
    }
    return style;
  }

  Widget _build(BuildContext context) {
    final row = _away.dx == 0;
    final caption = _fit(
      context,
      row ? _button + 14 : 124,
      row ? 12.5 : 13.5,
    );
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _close(null),
              child: FadeTransition(
                opacity: _fade,
                child: const ColoredBox(color: Color(0x99000000)),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: _anchor,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _lift,
                builder: (context, child) => Transform.rotate(
                  angle: _tilt * _lift.value,
                  child: Transform.scale(
                    scale: 1 + 0.05 * _lift.value,
                    child: child,
                  ),
                ),
                child: widget.preview(context, true),
              ),
            ),
          ),
          Positioned(
            left: _origin.dx - 26,
            top: _origin.dy - 26,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _fade,
                builder: (context, _) => Opacity(
                  opacity: _fade.value * 0.9,
                  child: Transform.scale(
                    scale: 0.4 + 0.6 * _fade.value,
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          for (final (index, action) in widget.actions.indexed)
            _HaloButton(
              action: action,
              index: index,
              origin: _origin,
              spot: _spots[index],
              motion: _steps[index],
              hovered: _hovered,
              onTap: () => _close(index),
              onHover: (index) => _hovered.value = index,
            ),
          for (final (index, action) in widget.actions.indexed)
            _HaloCaption(
              action: action,
              index: index,
              spot: _spots[index],
              away: _away,
              motion: _steps[index],
              hovered: _hovered,
              style: caption,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPressStart: (details) => open(details.globalPosition),
      onLongPressMoveUpdate: (details) => _slide(details.globalPosition),
      onLongPressEnd: (_) {
        if (_hovered.value != null) _close(_hovered.value);
      },
      onSecondaryTapUp: (details) => open(details.globalPosition),
      child: Opacity(opacity: _entry == null ? 1 : 0, child: widget.child),
    );
  }
}

class _HaloButton extends StatelessWidget {
  const _HaloButton({
    required this.action,
    required this.index,
    required this.origin,
    required this.spot,
    required this.motion,
    required this.hovered,
    required this.onTap,
    required this.onHover,
  });

  static const _size = HoldMenuState._button;

  final HoldMenuAction action;
  final int index;
  final Offset origin;
  final Offset spot;
  final Animation<double> motion;
  final ValueListenable<int?> hovered;
  final VoidCallback onTap;
  final ValueChanged<int?> onHover;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final tone = action.danger ? context.tokens.danger : scheme.primary;

    return AnimatedBuilder(
      animation: motion,
      builder: (context, child) {
        final t = motion.value;
        final at = Offset.lerp(origin, spot, t)!;
        return Positioned(
          left: at.dx - _size / 2,
          top: at.dy - _size / 2,
          width: _size,
          height: _size,
          child: Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.4 + 0.6 * t, child: child),
          ),
        );
      },
      child: Semantics(
        button: true,
        label: action.label,
        excludeSemantics: true,
        child: MouseRegion(
          onEnter: (_) => onHover(index),
          onExit: (_) {
            if (hovered.value == index) onHover(null);
          },
          child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ValueListenableBuilder<int?>(
            valueListenable: hovered,
            builder: (context, current, _) {
              final on = current == index;
              return AnimatedScale(
                scale: on ? 1.18 : 1,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? tone : scheme.surface,
                    border: Border.all(
                      color: on
                          ? Colors.white.withValues(alpha: 0.7)
                          : tone.withValues(alpha: action.danger ? 0.35 : 0.12),
                      width: on ? 2 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (on ? tone : Colors.black)
                            .withValues(alpha: on ? 0.45 : 0.28),
                        blurRadius: on ? 22 : 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Icon(
                    action.icon,
                    size: 22,
                    color: on
                        ? Colors.white
                        : action.danger
                            ? tone
                            : scheme.onSurface,
                  ),
                ),
              );
            },
          ),
        ),
        ),
      ),
    );
  }
}

class _HaloCaption extends StatelessWidget {
  const _HaloCaption({
    required this.action,
    required this.index,
    required this.spot,
    required this.away,
    required this.motion,
    required this.hovered,
    required this.style,
  });

  final HoldMenuAction action;
  final int index;
  final Offset spot;
  final Offset away;
  final TextStyle style;
  final Animation<double> motion;
  final ValueListenable<int?> hovered;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final tone = action.danger ? context.tokens.danger : scheme.primary;
    final row = away.dx == 0;
    final gap = HoldMenuState._button / 2 + 6;
    final at = spot + away * gap;
    final shift = row
        ? Offset(-0.5, away.dy < 0 ? -1 : 0)
        : Offset(away.dx < 0 ? -1 : 0, -0.5);
    final pad = row ? 2.0 : 8.0;
    final width = row ? HoldMenuState._button + 18 : 140.0;

    return Positioned(
      left: at.dx,
      top: at.dy,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: motion,
          builder: (context, child) {
            final t = motion.value.clamp(0.0, 1.0);
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: away * -10 * (1 - t),
                child: child,
              ),
            );
          },
          child: FractionalTranslation(
            translation: shift,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: width,
              ),
              child: ValueListenableBuilder<int?>(
                valueListenable: hovered,
                builder: (context, current, _) {
                  final on = current == index;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: EdgeInsets.symmetric(
                      horizontal: pad,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: on ? tone : tone.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      action.label,
                      textAlign: row
                          ? TextAlign.center
                          : away.dx < 0
                              ? TextAlign.end
                              : TextAlign.start,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: style.copyWith(
                        color: on || !action.danger
                            ? Colors.white
                            : Color.lerp(tone, Colors.white, 0.35),
                        shadows: on
                            ? null
                            : const [
                                Shadow(color: Color(0x99000000), blurRadius: 6),
                              ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
