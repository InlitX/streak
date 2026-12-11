import 'package:flutter/material.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/period_nav.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/data/focus_stats.dart';

class FocusPeriodBar extends StatelessWidget {
  const FocusPeriodBar({
    super.key,
    required this.range,
    required this.offset,
    required this.stats,
    required this.onOffset,
    this.accent,
  });

  final FocusRange range;
  final int offset;
  final FocusStats stats;
  final ValueChanged<int> onOffset;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final label = periodLabel(
      context,
      PeriodKind.values[range.index],
      offset,
      stats.buckets.first,
    );
    final summary = stats.rangeCount == 0
        ? context.l10n.focus_period_sessions(0)
        : '${formatHoursShort(stats.rangeSeconds)}  ·  '
            '${context.l10n.focus_period_sessions(stats.rangeCount)}';

    return PeriodBar(
      label: label,
      summary: summary,
      offset: offset,
      onOffset: onOffset,
      accent: accent,
    );
  }
}
