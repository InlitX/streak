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
    required this.builder,
    this.oldest,
  });

  final int offset;
  final int? oldest;
  final ValueChanged<int> onOffset;
  final Widget Function(int offset) builder;

  @override
  State<PeriodSwipe> createState() => _PeriodSwipeState();
}

class _PeriodSwipeState extends State<PeriodSwipe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drag = AnimationController.unbounded(
    vsync: this,
  )..addListener(_follow);
  var _side = 0;
  int? _from;

  bool get _canBack => widget.oldest == null || widget.offset > widget.oldest!;
  bool get _canForward => widget.offset < 0;

  @override
  void didUpdateWidget(PeriodSwipe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offset == widget.offset) return;
    _from = oldWidget.offset;
    final turn = widget.offset < oldWidget.offset ? -1 : 1;
    _drag.value = (_drag.value + turn).clamp(-1.0, 1.0);
    _settle();
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  double get _sign =>
      Directionality.of(context) == TextDirection.rtl ? -1 : 1;

  void _follow() {
    final side = _drag.value.sign.toInt();
    if (side == _side) return;
    setState(() {
      _side = side;
      if (side == 0) _from = null;
    });
  }

  void _settle() => _drag.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );

  int? get _neighbour {
    if (_side == 0) return null;
    final from = _from;
    if (from != null && (from < widget.offset) == (_side > 0)) return from;
    if (_side > 0) return _canBack ? widget.offset - 1 : null;
    return _canForward ? widget.offset + 1 : null;
  }

  void _update(DragUpdateDetails details) {
    final delta = details.primaryDelta! * _sign / context.size!.width;
    final next = _drag.value + delta;
    final open = next > 0 ? _canBack : _canForward;
    _drag.value =
        (open ? next : _drag.value + delta * 0.2).clamp(-1.0, 1.0);
  }

  void _end(DragEndDetails details) {
    final speed = (details.primaryVelocity ?? 0) * _sign;
    final moved = _drag.value;
    final past = moved > 0 && (speed > 450 || moved > 0.3 && speed > -450);
    final future = moved < 0 && (speed < -450 || moved < -0.3 && speed < 450);
    if (past && _canBack) {
      widget.onOffset(widget.offset - 1);
    } else if (future && _canForward) {
      widget.onOffset(widget.offset + 1);
    } else {
      _settle();
    }
  }

  Widget _page(int offset, int place) {
    final beside = place == 0 ? null : 0.0;
    return Positioned(
      key: ValueKey(offset),
      left: beside,
      right: beside,
      top: beside,
      child: AnimatedBuilder(
        animation: _drag,
        builder: (context, child) => FractionalTranslation(
          translation: Offset((_drag.value - place) * _sign, 0),
          child: child,
        ),
        child: ExcludeSemantics(
          excluding: place != 0,
          child: widget.builder(offset),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final neighbour = _neighbour;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _drag.stop(),
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _settle,
      child: ClipRect(
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            _page(widget.offset, 0),
            if (neighbour != null) _page(neighbour, _side),
          ],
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
