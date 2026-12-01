import 'package:flutter/material.dart';
import 'package:streak/app/theme/app_theme.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/room/data/coin_ledger.dart';
import 'package:streak/features/room/data/room_art.dart';
import 'package:streak/features/room/data/room_catalog.dart';
import 'package:streak/features/room/data/room_item.dart';
import 'package:streak/features/room/data/room_layout.dart';
import 'package:streak/features/room/data/room_names.dart';
import 'package:streak/features/room/state/room_controller.dart';
import 'package:streak/features/room/widgets/room_goals_sheet.dart';
import 'package:streak/features/room/widgets/room_painter.dart';
import 'package:streak/features/room/widgets/room_view.dart';

const Color roomInk = Color(0xFFF3EEE6);
const Color roomBack = Color(0xFF16141D);
const Color roomCard = Color(0xFF221F2B);
const Color roomCardHi = Color(0xFF2C2837);
const Color roomGold = Color(0xFFE8B931);

Color roomAccent(BuildContext context) =>
    AppTheme.adaptAccent(Theme.of(context).colorScheme.primary, true);

Color roomOnAccent(BuildContext context) =>
    roomAccent(context).computeLuminance() > 0.45
        ? const Color(0xFF16141D)
        : Colors.white;

sealed class RoomPick {}

class RoomPickItem extends RoomPick {
  RoomPickItem(this.item);
  final RoomItem item;
}

class RoomPickTry extends RoomPick {
  RoomPickTry(this.item);
  final RoomItem item;
}

class RoomPickStyle extends RoomPick {
  RoomPickStyle(this.key);
  final String key;
}

String roomCategoryName(BuildContext context, RoomCategory category) {
  final l = context.l10n;
  return switch (category) {
    RoomCategory.beds => l.room_cat_beds,
    RoomCategory.seating => l.room_cat_seating,
    RoomCategory.tables => l.room_cat_tables,
    RoomCategory.storage => l.room_cat_storage,
    RoomCategory.tech => l.room_cat_tech,
    RoomCategory.lights => l.room_cat_lights,
    RoomCategory.plants => l.room_cat_plants,
    RoomCategory.decor => l.room_cat_decor,
    RoomCategory.rugs => l.room_cat_rugs,
    RoomCategory.frames => l.room_cat_frames,
    RoomCategory.clocks => l.room_cat_clocks,
    RoomCategory.pets => l.room_cat_pets,
  };
}

IconData roomCategoryIcon(RoomCategory category) => switch (category) {
      RoomCategory.beds => LucideIcons.bedDouble,
      RoomCategory.seating => LucideIcons.armchair,
      RoomCategory.tables => LucideIcons.lampDesk,
      RoomCategory.storage => LucideIcons.archive,
      RoomCategory.tech => LucideIcons.monitor,
      RoomCategory.lights => LucideIcons.lamp,
      RoomCategory.plants => LucideIcons.sprout,
      RoomCategory.decor => LucideIcons.bookOpen,
      RoomCategory.rugs => LucideIcons.layers,
      RoomCategory.frames => LucideIcons.image,
      RoomCategory.clocks => LucideIcons.clock,
      RoomCategory.pets => LucideIcons.pawPrint,
    };

enum RoomSection { furniture, decor, pets, room, saved }

List<(IconData, String)> roomHints(BuildContext context, RoomItem item) {
  final l = context.l10n;
  final out = <(IconData, String)>[];
  switch (item.kind) {
    case RoomKind.wall:
      out.add((LucideIcons.frame, l.room_hint_hang));
    case RoomKind.photo:
      out
        ..add((LucideIcons.frame, l.room_hint_hang))
        ..add((LucideIcons.image, l.room_hint_photo));
    case RoomKind.clock:
      out
        ..add((LucideIcons.frame, l.room_hint_hang))
        ..add((LucideIcons.timer, l.room_hint_clock));
    case RoomKind.curtain:
    case RoomKind.bench:
      out.add((LucideIcons.appWindow, l.room_hint_window));
    case RoomKind.rug:
      out.add((LucideIcons.layers, l.room_hint_rug));
    case RoomKind.cloth:
      out.add((LucideIcons.layers2, item.model == 'mat' ? l.room_hint_cloth_small : l.room_hint_cloth_big));
    case RoomKind.pet:
      out
        ..add((LucideIcons.pawPrint, l.room_hint_pet))
        ..add((LucideIcons.heart, l.room_hint_mood));
    case RoomKind.small:
      out.add((LucideIcons.layers2, l.room_hint_small));
      if (item.model == 'monitor') out.add((LucideIcons.monitor, l.room_hint_monitor));
    case RoomKind.glow:
      out
        ..add((LucideIcons.layers2, l.room_hint_small))
        ..add((LucideIcons.lightbulb, l.room_hint_lamp));
    case RoomKind.lamp:
      out
        ..add((LucideIcons.move, l.room_hint_free))
        ..add((LucideIcons.lightbulb, l.room_hint_lamp));
    case RoomKind.floor:
    case RoomKind.surface:
      out.add(item.hugsWall
          ? (LucideIcons.panelLeft, l.room_hint_hug)
          : (LucideIcons.move, l.room_hint_free));
      if (item.kind == RoomKind.surface) out.add((LucideIcons.layers2, l.room_hint_surface));
  }
  return out;
}

const Map<RoomSection, List<RoomCategory>> roomSections = {
  RoomSection.furniture: [
    RoomCategory.beds,
    RoomCategory.seating,
    RoomCategory.tables,
    RoomCategory.storage,
    RoomCategory.tech,
  ],
  RoomSection.decor: [
    RoomCategory.lights,
    RoomCategory.frames,
    RoomCategory.plants,
    RoomCategory.rugs,
    RoomCategory.clocks,
    RoomCategory.decor,
  ],
  RoomSection.pets: [RoomCategory.pets],
};

List<List<RoomItem>> roomModels(Iterable<RoomItem> items) {
  final groups = <String, List<RoomItem>>{};
  for (final item in items) {
    (groups[item.model] ??= []).add(item);
  }
  return groups.values.toList();
}

Future<RoomPick?> openRoomShop(
  BuildContext context, {
  required RoomController room,
  required int balance,
  required CoinLedger ledger,
  required int bestStreak,
}) =>
    Navigator.of(context).push<RoomPick>(
      PageRouteBuilder(
        opaque: false,
        barrierColor: const Color(0x8C0B0A10),
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (_, __, ___) => RoomShopPage(
          room: room,
          balance: balance,
          ledger: ledger,
          bestStreak: bestStreak,
        ),
        transitionsBuilder: (_, animation, __, child) {
          final curve = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutQuart,
            reverseCurve: Curves.easeInCubic,
          );
          return AnimatedBuilder(
            animation: curve,
            child: child,
            builder: (context, child) => FractionalTranslation(
              translation: Offset(0, 1 - curve.value),
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(top: Radius.circular(28 * (1 - curve.value))),
                child: child,
              ),
            ),
          );
        },
      ),
    );

class RoomCoins extends StatelessWidget {
  const RoomCoins({super.key, required this.value, this.size = 14, this.color});

  final int value;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(LucideIcons.coins, size: size, color: roomGold),
        SizedBox(width: size * 0.35),
        Text(
          '$value',
          style: sheetHeadingStyle(context, size: size, color: color ?? roomInk),
        ),
      ],
    );
  }
}

class RoomShopPage extends StatefulWidget {
  const RoomShopPage({
    super.key,
    required this.room,
    required this.balance,
    required this.ledger,
    required this.bestStreak,
  });

  final RoomController room;
  final int balance;
  final CoinLedger ledger;
  final int bestStreak;

  @override
  State<RoomShopPage> createState() => _RoomShopPageState();
}

class _RoomShopPageState extends State<RoomShopPage> {
  static const _order = RoomSection.values;
  late final PageController _pages = PageController();
  int _index = 0;
  final Map<RoomSection, RoomCategory?> _filters = {};
  bool _affordable = false;
  final bool _warm = RoomArt.hasAll(RoomArt.shop);
  late final Future<void> _art = RoomArt.loadAll(RoomArt.shop);

  RoomController get room => widget.room;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) {
    setState(() => _index = index);
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _earn() => showRoomCoins(
        context,
        ledger: widget.ledger,
        bestStreak: widget.bestStreak,
        balance: widget.balance,
      );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: roomBack,
      appBar: AppBar(
        backgroundColor: roomBack,
        surfaceTintColor: Colors.transparent,
        foregroundColor: roomInk,
        leading: IconButton(
          tooltip: l.close,
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(LucideIcons.chevronDown),
        ),
        title: Text(l.room_shop, style: sheetTitleStyle(context, color: roomInk)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Material(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _earn,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 7, 10, 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RoomCoins(value: widget.balance, size: 15),
                      const SizedBox(width: 6),
                      Icon(LucideIcons.circleHelp, size: 15, color: roomInk.withValues(alpha: 0.5)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: FutureBuilder<void>(
        future: _art,
        builder: (context, snap) {
          if (!_warm && snap.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }
          return Column(
            children: [
              _tabs(context),
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: _order.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) => _page(context, _order[i]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tabs(BuildContext context) {
    final l = context.l10n;
    final saved = room.storedTotal;
    final tabs = <(IconData, String)>[
      (LucideIcons.sofa, l.room_section_furniture),
      (LucideIcons.flower2, l.room_section_decor),
      (LucideIcons.pawPrint, l.room_section_pets),
      (LucideIcons.paintRoller, l.room_section_room),
      (LucideIcons.packageOpen, l.room_section_saved),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Container(
        height: 64,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: roomCard,
          borderRadius: BorderRadius.circular(20),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth / tabs.length;
            return AnimatedBuilder(
              animation: _pages,
              builder: (context, _) {
                final page = _pages.hasClients && _pages.position.haveDimensions
                    ? (_pages.page ?? _index.toDouble())
                    : _index.toDouble();
                return Stack(
                  children: [
                    Positioned(
                      left: page * width,
                      top: 0,
                      bottom: 0,
                      width: width,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: roomInk,
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < tabs.length; i++)
                          Expanded(
                            child: _Tab(
                              icon: tabs[i].$1,
                              label: tabs[i].$2,
                              amount: (1 - (page - i).abs()).clamp(0.0, 1.0),
                              badge: _order[i] == RoomSection.saved && saved > 0 ? saved : 0,
                              onTap: () => _go(i),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _page(BuildContext context, RoomSection section) {
    switch (section) {
      case RoomSection.room:
        return _styles(context);
      case RoomSection.saved:
        return _saved(context);
      default:
        return _catalog(context, section);
    }
  }

  int _cheapest(List<RoomItem> variants) =>
      variants.map((v) => v.price).reduce((a, b) => a < b ? a : b);

  Widget _catalog(BuildContext context, RoomSection section) {
    final l = context.l10n;
    final categories = roomSections[section]!;
    final filter = _filters[section];
    final items = roomItems.where((item) => filter == null
        ? categories.contains(item.category)
        : item.category == filter);
    final models = roomModels(items)
      ..sort((p, q) {
        final c = categories.indexOf(p.first.category).compareTo(categories.indexOf(q.first.category));
        return c != 0 ? c : _cheapest(p).compareTo(_cheapest(q));
      });
    final shown = _affordable
        ? models
            .where((m) => m.any((v) => widget.balance >= v.price || room.stored(v.id) > 0))
            .toList()
        : models;
    return CustomScrollView(
      key: PageStorageKey(section),
      slivers: [
        SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (categories.length > 1)
                  for (final c in categories)
                    _Filter(
                        icon: roomCategoryIcon(c),
                        label: roomCategoryName(context, c),
                        selected: filter == c,
                        onTap: () => setState(() => _filters[section] = filter == c ? null : c),
                      ),
                  _Filter(
                    icon: LucideIcons.coins,
                    label: l.room_affordable,
                    selected: _affordable,
                    onTap: () => setState(() => _affordable = !_affordable),
                  ),
                ],
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 200,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.8,
            ),
            itemCount: shown.length,
            itemBuilder: (context, i) => _ModelCard(
              variants: shown[i],
              room: room,
              balance: widget.balance,
              onTap: () => _open(shown[i]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _saved(BuildContext context) {
    final items = [
      for (final item in roomItems)
        if (room.stored(item.id) > 0) item,
    ];
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 0, 40, 80),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: roomAccent(context).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(LucideIcons.packageOpen, size: 40, color: roomAccent(context)),
              ),
              const SizedBox(height: 18),
              Text(
                context.l10n.room_section_saved,
                style: sheetHeadingStyle(context, size: 17, color: roomInk),
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.room_saved_empty,
                textAlign: TextAlign.center,
                style: sheetBodyStyle(context, color: roomInk.withValues(alpha: 0.6)),
              ),
            ],
          ),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 140,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.85,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        return _Card(
          onTap: () => Navigator.of(context).pop(RoomPickItem(item)),
          child: Column(
            children: [
              Expanded(child: Center(child: RoomSprite(look: item.looks.first, size: 72, fill: true))),
              Text(
                roomModelName(context.l10n, item.model),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sheetLabelStyle(context, color: roomInk),
              ),
              const SizedBox(height: 2),
              Text(
                context.l10n.room_stored('${room.stored(item.id)}'),
                style: sheetLabelStyle(context, size: 12, color: roomAccent(context)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _styles(BuildContext context) {
    final l = context.l10n;
    Widget grid(String prefix, int count, int current) => SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 170,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.05,
          ),
          itemCount: count,
          itemBuilder: (context, i) {
            final key = '$prefix$i';
            final owned = room.ownsStyle(key);
            return _Card(
              selected: i == current,
              onTap: () => _openStyle(key),
              child: Column(
                children: [
                  Expanded(
                    child: _MiniRoom(
                      wall: prefix == 'w' ? i : room.wall,
                      floor: prefix == 'f' ? i : room.floor,
                      room: room,
                      empty: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  i == current
                      ? Icon(LucideIcons.check, size: 16, color: roomAccent(context))
                      : owned
                          ? Text(l.room_owned, style: sheetLabelStyle(context, size: 12, color: roomAccent(context)))
                          : const RoomCoins(value: roomStylePrice, size: 12),
                ],
              ),
            );
          },
        );

    Widget header(String text) => SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
            child: Text(text, style: sheetHeadingStyle(context, color: roomInk)),
          ),
        );

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverMainAxisGroup(
            slivers: [
              header(l.room_walls),
              grid('w', roomWalls, room.wall),
              header(l.room_floors),
              grid('f', roomFloors, room.floor),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _open(List<RoomItem> variants) async {
    final pick = await showModalBottomSheet<RoomPick>(
      context: context,
      backgroundColor: roomCard,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _Detail(variants: variants, room: room, balance: widget.balance),
    );
    if (pick != null && mounted) Navigator.of(context).pop(pick);
  }

  Future<void> _openStyle(String key) async {
    final l = context.l10n;
    final owned = room.ownsStyle(key);
    final wall = key.startsWith('w') ? int.parse(key.substring(1)) : room.wall;
    final floor = key.startsWith('f') ? int.parse(key.substring(1)) : room.floor;
    final afford = widget.balance >= roomStylePrice;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: roomCard,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: roomWidth / roomHeight,
                child: _MiniRoom(wall: wall, floor: floor, room: room),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: _BuyButton(
                  label: owned
                      ? l.room_apply
                      : afford
                          ? l.room_buy
                          : l.room_need('${roomStylePrice - widget.balance}'),
                  price: owned ? null : roomStylePrice,
                  onPressed: owned || afford ? () => Navigator.of(sheet).pop(true) : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop(RoomPickStyle(key));
  }
}

class _MiniRoom extends StatefulWidget {
  const _MiniRoom({
    required this.wall,
    required this.floor,
    required this.room,
    this.empty = false,
  });

  final int wall;
  final int floor;
  final RoomController room;
  final bool empty;

  @override
  State<_MiniRoom> createState() => _MiniRoomState();
}

class _MiniRoomState extends State<_MiniRoom> {
  final _tick = ValueNotifier(0);

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RoomCanvas(
      scene: RoomScene(
        layout: widget.empty ? RoomLayout(const []) : widget.room.layout,
        wall: widget.wall,
        floor: widget.floor,
        weather: RoomWeather.day,
      ),
      tick: _tick,
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.variants,
    required this.room,
    required this.balance,
    required this.onTap,
  });

  final List<RoomItem> variants;
  final RoomController room;
  final int balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final first = variants.first;
    final cheapest = variants.map((v) => v.price).reduce((a, b) => a < b ? a : b);
    final saved = variants.fold(0, (sum, v) => sum + room.stored(v.id));
    return _Card(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: RoomSprite(look: first.looks.first, size: 92, fill: true),
                  ),
                ),
                if (saved > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: _Badge(text: '$saved', color: roomAccent(context)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            roomModelName(l, first.model),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sheetHeadingStyle(context, size: 14, color: roomInk),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (variants.length > 1)
                Text(
                  '${l.room_from} ',
                  style: sheetLabelStyle(context, size: 12, color: roomInk.withValues(alpha: 0.55)),
                ),
              RoomCoins(
                value: cheapest,
                size: 12.5,
                color: balance >= cheapest ? roomInk : roomInk.withValues(alpha: 0.45),
              ),
              const Spacer(),
              if (variants.length > 1)
                Text(
                  '${variants.length}',
                  style: sheetLabelStyle(context, size: 12, color: roomInk.withValues(alpha: 0.55)),
                ),
              if (variants.length > 1) ...[
                const SizedBox(width: 3),
                Icon(LucideIcons.palette, size: 13, color: roomInk.withValues(alpha: 0.55)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Detail extends StatefulWidget {
  const _Detail({required this.variants, required this.room, required this.balance});

  final List<RoomItem> variants;
  final RoomController room;
  final int balance;

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  int _index = 0;
  int _look = 0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final item = widget.variants[_index];
    final stored = widget.room.stored(item.id);
    final afford = widget.balance >= item.price;
    final look = item.looks[_look % item.looks.length];
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: item.looks.length > 1
                  ? () => setState(() => _look = (_look + 1) % item.looks.length)
                  : null,
              child: Container(
                height: 200,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: roomBack,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Stack(
                  children: [
                    Center(child: RoomSprite(look: look, size: 150, fill: true)),
                    if (item.looks.length > 1)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Icon(LucideIcons.rotateCw, size: 18, color: roomInk.withValues(alpha: 0.5)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    roomModelName(l, item.model),
                    style: sheetTitleStyle(context, color: roomInk),
                  ),
                ),
                RoomCoins(value: item.price, size: 16),
              ],
            ),
            const SizedBox(height: 6),
            for (final hint in roomHints(context, item))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(hint.$1, size: 14, color: roomAccent(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hint.$2,
                        style: sheetLabelStyle(context, color: roomInk.withValues(alpha: 0.75)),
                      ),
                    ),
                  ],
                ),
              ),
            if (widget.variants.length > 1) ...[
              const SizedBox(height: 16),
              Text(l.room_variants, style: sheetLabelStyle(context, color: roomInk.withValues(alpha: 0.7))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < widget.variants.length; i++)
                    GestureDetector(
                      onTap: () => setState(() {
                        _index = i;
                        _look = 0;
                      }),
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: i == _index ? roomCardHi : roomBack,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: i == _index ? roomAccent(context) : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: Stack(
                          children: [
                            Center(child: RoomSprite(look: widget.variants[i].looks.first, size: 42, fill: true)),
                            if (widget.room.stored(widget.variants[i].id) > 0)
                              Positioned(
                                right: 4,
                                top: 4,
                                child: CircleAvatar(radius: 3.5, backgroundColor: roomAccent(context)),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: _BuyButton(
                label: stored > 0
                    ? '${l.room_place_free} · ${l.room_stored('$stored')}'
                    : afford
                        ? l.room_buy_place
                        : l.room_need('${item.price - widget.balance}'),
                price: stored > 0 ? null : item.price,
                onPressed: stored > 0 || afford ? () => Navigator.of(context).pop(RoomPickItem(item)) : null,
              ),
            ),
            if (stored <= 0) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: roomInk,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () => Navigator.of(context).pop(RoomPickTry(item)),
                  icon: const Icon(LucideIcons.eye, size: 18),
                  label: Text(l.room_try, style: sheetActionStyle(context, color: roomInk)),
                ),
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _BuyButton extends StatelessWidget {
  const _BuyButton({required this.label, required this.onPressed, this.price});

  final String label;
  final int? price;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: roomAccent(context),
        foregroundColor: roomOnAccent(context),
        disabledBackgroundColor: roomCardHi,
        disabledForegroundColor: roomInk.withValues(alpha: 0.5),
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      onPressed: onPressed,
      child: Text(label, style: sheetActionStyle(context, color: onPressed == null ? roomInk.withValues(alpha: 0.5) : roomOnAccent(context))),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, required this.onTap, this.selected = false});

  final Widget child;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: roomCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: selected ? BorderSide(color: roomAccent(context), width: 2) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(10), child: child),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.icon,
    required this.label,
    required this.amount,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final double amount;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(roomInk.withValues(alpha: 0.65), roomBack, amount)!;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Transform.scale(
            scale: 1 + 0.08 * amount,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 19, color: color),
                if (badge > 0)
                  Positioned(
                    right: -10,
                    top: -6,
                    child: _Badge(text: '$badge', color: roomAccent(context)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(
              label,
              maxLines: 1,
              style: sheetLabelStyle(context, size: 11.5, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _Filter extends StatelessWidget {
  const _Filter({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? roomOnAccent(context) : roomInk.withValues(alpha: 0.75);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(9, 6, 11, 6),
        decoration: BoxDecoration(
          color: selected ? roomAccent(context) : roomCard,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(label, style: sheetLabelStyle(context, size: 12, color: color)),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: sheetLabelStyle(context, size: 10.5, color: roomBack)),
    );
  }
}
