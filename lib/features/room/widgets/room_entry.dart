import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/room/data/room_layout.dart';
import 'package:streak/features/room/pages/room_page.dart';
import 'package:streak/features/room/state/room_controller.dart';
import 'package:streak/features/room/widgets/room_painter.dart';
import 'package:streak/features/room/widgets/room_view.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/todos/state/todos_controller.dart';

class RoomEntry extends StatefulWidget {
  const RoomEntry({super.key});

  @override
  State<RoomEntry> createState() => _RoomEntryState();
}

class _RoomEntryState extends State<RoomEntry> {
  final _tick = ValueNotifier(0);
  String _key = '';
  bool _ready = false;

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  static final RoomLayout _demo = RoomLayout(roomShowcase());

  void _load() {
    if (_key.isNotEmpty) return;
    _key = 'demo';
    loadRoomArt(_demo, 6, 0).then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!context.watch<SettingsController>().islandEnabled ||
        !TickerMode.valuesOf(context).enabled) {
      return const SizedBox.shrink();
    }
    final room = context.watch<RoomController>();
    final ledger = room.ledgerFor(
      context.watch<HabitsController>().withArchived,
      context.select<FocusController, List<FocusSession>>((f) => f.sessions),
      context.read<TodosController>().all,
      context.select<TodosController, int>((t) => t.doneCount),
    );
    final balance = room.balanceFrom(ledger);
    _load();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final back = dark ? const Color(0xFF1E1B26) : const Color(0xFF2A2433);
    const ink = Color(0xFFF3EEE6);
    final grow = MediaQuery.textScalerOf(context).scale(14) / 14;
    final height = 132 * grow.clamp(1.0, 1.9);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: back,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => AppNavigator.push(const RoomPage()),
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                if (_ready)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final pixel = box.maxHeight / 120;
                          const focus = Offset(150, 100);
                          final origin = Offset(box.maxWidth * 0.68, box.maxHeight * 0.48) - focus * pixel;
                          return CustomPaint(
                            painter: RoomPainter(
                              scene: RoomScene(
                                layout: _demo,
                                wall: 6,
                                floor: 0,
                                weather: RoomWeather.day,
                              ),
                              tick: _tick,
                              origin: origin,
                              pixel: pixel,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [back, back.withValues(alpha: 0.85), back.withValues(alpha: 0)],
                        stops: const [0.3, 0.5, 0.85],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.coins, size: 15, color: Color(0xFFE8B931)),
                          const SizedBox(width: 6),
                          Text(
                            '$balance',
                            style: sheetHeadingStyle(context, size: 15, color: ink),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.l10n.room_title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: sheetTitleStyle(context, size: 20, color: ink),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.l10n.room_things('${room.placed.length}'),
                            style: sheetBodyStyle(
                              context,
                              size: 12.5,
                              color: ink.withValues(alpha: 0.72),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
