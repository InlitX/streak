import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/sheet_type.dart';

enum PeriodKind { week, month, year }

String periodLabel(
  BuildContext context,
  PeriodKind kind,
  int offset,
  DateTime start,
) {
  final locale = Localizations.localeOf(context).toString();
  switch (kind) {
    case PeriodKind.week:
      if (offset == 0) return context.l10n.period_this_week;
      if (offset == -1) return context.l10n.period_last_week;
      return context.l10n.period_week_of(DateFormat.MMMd(locale).format(start));
    case PeriodKind.month:
      if (offset == 0) return context.l10n.period_this_month;
      if (offset == -1) return context.l10n.period_last_month;
      return DateFormat.yMMMM(locale).format(start);
    case PeriodKind.year:
      if (offset == 0) return context.l10n.period_this_year;
      if (offset == -1) return context.l10n.period_last_year;
      return '${start.year}';
  }
}

class PeriodBar extends StatelessWidget {
  const PeriodBar({
    super.key,
    required this.label,
    required this.summary,
    required this.offset,
    required this.onOffset,
    this.oldest,
    this.accent,
  });

  final String label;
  final String summary;
  final int offset;
  final int? oldest;
  final ValueChanged<int> onOffset;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final tint = accent ?? context.colors.primary;
    final back = oldest == null || offset > oldest!;

    return Row(
      children: [
        _Arrow(
          icon: LucideIcons.chevronLeft,
          tooltip: context.l10n.a11y_previous_week,
          onTap: back ? () => onOffset(offset - 1) : null,
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: offset < 0 ? () => onOffset(0) : null,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: Text(
                          label,
                          key: ValueKey(label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: sheetHeadingStyle(
                            context,
                            size: 14.5,
                            color: tint,
                          ),
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: offset < 0
                          ? Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 6,
                              ),
                              child: Icon(
                                LucideIcons.undo2,
                                size: 13,
                                color: tint.withValues(alpha: 0.8),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: sheetLabelStyle(context, size: 11.5),
                ),
              ],
            ),
          ),
        ),
        _Arrow(
          icon: LucideIcons.chevronRight,
          tooltip: context.l10n.a11y_next_week,
          onTap: offset < 0 ? () => onOffset(offset + 1) : null,
        ),
      ],
    );
  }
}

class PeriodSwipe extends StatefulWidget {
  const PeriodSwipe({
    super.key,
    required this.offset,
    required this.onOffset,
    required this.child,
    this.oldest,
  });

  final int offset;
  final int? oldest;
  final ValueChanged<int> onOffset;
  final Widget child;

  @override
  State<PeriodSwipe> createState() => _PeriodSwipeState();
}

class _PeriodSwipeState extends State<PeriodSwipe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drag = AnimationController.unbounded(
    vsync: this,
  );
  var _toPast = true;

  bool get _canBack => widget.oldest == null || widget.offset > widget.oldest!;
  bool get _canForward => widget.offset < 0;

  @override
  void didUpdateWidget(PeriodSwipe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offset != widget.offset) {
      _toPast = widget.offset < oldWidget.offset;
    }
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  double get _sign =>
      Directionality.of(context) == TextDirection.rtl ? -1 : 1;

  void _update(DragUpdateDetails details) {
    final delta = details.primaryDelta! * _sign;
    final next = _drag.value + delta;
    final open = next > 0 ? _canBack : _canForward;
    _drag.value = open ? next : _drag.value + delta * 0.2;
  }

  void _end(DragEndDetails details, double width) {
    final speed = (details.primaryVelocity ?? 0) * _sign;
    final moved = _drag.value;
    final past = moved > 0 && (moved > width * 0.18 || speed > 450);
    final future = moved < 0 && (moved < -width * 0.18 || speed < -450);
    if (past && _canBack) {
      widget.onOffset(widget.offset - 1);
    } else if (future && _canForward) {
      widget.onOffset(widget.offset + 1);
    }
    _drag.animateTo(
      0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sign = _sign;
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: (details) => _end(details, box.maxWidth),
        onHorizontalDragCancel: () => _drag.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
        ),
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _drag,
            builder: (context, child) => Transform.translate(
              offset: Offset(_drag.value * 0.45 * sign, 0),
              child: child,
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final incoming = child.key == ValueKey(widget.offset);
                final side = (_toPast ? -1.0 : 1.0) * sign;
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: Offset((incoming ? side : -side) * 0.3, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: KeyedSubtree(
                key: ValueKey(widget.offset),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = sheetStyle(context);
    final muted = context.tokens.muted;
    final enabled = onTap != null;

    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: enabled ? 1 : 0.25,
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerHighest.withValues(
                alpha: style == 0 ? 0 : 0.55,
              ),
              borderRadius: BorderRadius.circular(style == 2 ? 18 : 12),
            ),
            child: Icon(icon, size: 17, color: muted),
          ),
        ),
      ),
    );
  }
}
