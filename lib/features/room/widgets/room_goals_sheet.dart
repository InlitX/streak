import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/room/data/coin_ledger.dart';
import 'package:streak/features/room/data/room_goals.dart';
import 'package:streak/features/room/widgets/room_shop.dart';

IconData roomGoalIcon(RoomGoalKind kind) => switch (kind) {
      RoomGoalKind.streak => LucideIcons.flame,
      RoomGoalKind.checks => LucideIcons.circleCheck,
      RoomGoalKind.perfect => LucideIcons.sparkles,
      RoomGoalKind.focus => LucideIcons.timer,
      RoomGoalKind.todos => LucideIcons.listChecks,
    };

String roomGoalName(BuildContext context, RoomGoalKind kind) {
  final l = context.l10n;
  return switch (kind) {
    RoomGoalKind.streak => l.room_goal_streak,
    RoomGoalKind.checks => l.room_goal_checks,
    RoomGoalKind.perfect => l.room_goal_perfect,
    RoomGoalKind.focus => l.room_goal_focus,
    RoomGoalKind.todos => l.room_goal_todos,
  };
}

Future<void> showRoomCoins(
  BuildContext context, {
  required CoinLedger ledger,
  required int bestStreak,
  required int balance,
}) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: roomCard,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _CoinsSheet(ledger: ledger, bestStreak: bestStreak, balance: balance),
    );

class _CoinsSheet extends StatelessWidget {
  const _CoinsSheet({required this.ledger, required this.bestStreak, required this.balance});

  final CoinLedger ledger;
  final int bestStreak;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final accent = roomAccent(context);
    final faint = roomInk.withValues(alpha: 0.55);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Row(
              children: [
                Expanded(child: Text(l.room_coins_title, style: sheetTitleStyle(context, color: roomInk))),
                RoomCoins(value: balance, size: 18),
              ],
            ),
            const SizedBox(height: 18),
            Text(l.room_goals, style: sheetHeadingStyle(context, color: roomInk)),
            const SizedBox(height: 10),
            for (final kind in RoomGoalKind.values) _row(context, kind),
            const SizedBox(height: 14),
            Text(l.room_earn, style: sheetHeadingStyle(context, color: roomInk)),
            const SizedBox(height: 10),
            for (final (icon, text) in [
              (LucideIcons.circleCheck, l.island_how_check),
              (LucideIcons.timer, l.island_how_focus),
              (LucideIcons.listChecks, l.island_how_todo),
              (LucideIcons.sparkles, l.island_how_perfect),
              (LucideIcons.flame, l.island_how_streak),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Icon(icon, size: 16, color: accent),
                    const SizedBox(width: 10),
                    Expanded(child: Text(text, style: sheetBodyStyle(context, color: roomInk))),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(l.island_how_note, style: sheetLabelStyle(context, color: faint)),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, RoomGoalKind kind) {
    final l = context.l10n;
    final accent = roomAccent(context);
    final goals = roomGoals(kind);
    final value = roomGoalValue(kind, ledger, bestStreak);
    final done = goals.where((g) => value >= g.target).length;
    final next = done < goals.length ? goals[done] : null;
    final from = done == 0 ? 0 : goals[done - 1].target;
    final progress = next == null ? 1.0 : ((value - from) / (next.target - from)).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: roomBack, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(roomGoalIcon(kind), size: 17, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  roomGoalName(context, kind),
                  style: sheetHeadingStyle(context, size: 14, color: roomInk),
                ),
              ),
              if (next == null)
                Text(l.room_goal_all_done, style: sheetLabelStyle(context, size: 12, color: accent))
              else ...[
                Text(
                  '$value / ${next.target}',
                  style: sheetLabelStyle(context, size: 12, color: roomInk.withValues(alpha: 0.7)),
                ),
                const SizedBox(width: 10),
                RoomCoins(value: next.reward, size: 12.5),
              ],
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: roomCardHi,
              valueColor: AlwaysStoppedAnimation(accent),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < goals.length; i++) ...[
                Icon(
                  i < done ? LucideIcons.circleCheck : LucideIcons.circle,
                  size: 13,
                  color: i < done ? accent : roomInk.withValues(alpha: 0.25),
                ),
                const SizedBox(width: 4),
              ],
              const Spacer(),
              if (kind == RoomGoalKind.streak && next != null)
                Text(
                  l.room_goal_per_habit,
                  style: sheetLabelStyle(context, size: 11.5, color: roomInk.withValues(alpha: 0.5)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
