import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/core/widgets/cover_action_button.dart';
import 'package:streak/core/widgets/cover_mover.dart';
import 'package:streak/core/icons/habit_emojis.dart';
import 'package:streak/core/icons/habit_glyph.dart';
import 'package:streak/core/icons/habit_icons.dart';
import 'package:streak/features/habits/data/category.dart';
import 'package:streak/features/habits/state/categories_controller.dart';
import 'package:streak/features/habits/widgets/category_editor_sheet.dart';
import 'package:streak/features/habits/widgets/custom_emoji_field.dart';
import 'package:streak/features/habits/widgets/icon_photo_field.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

class HabitPreview extends StatelessWidget {
  const HabitPreview({
    super.key,required this.icon, required this.color, required this.name, this.photo = ''});

  final String icon;
  final Color color;
  final String name;
  final String photo;

  static const _duration = Duration(milliseconds: 240);

  @override
  Widget build(BuildContext context) {
    final empty = name.isEmpty;
    final color = this.color.shownIn(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          AnimatedContainer(
            duration: _duration,
            curve: Curves.easeOut,
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(24),
            ),
            child: HabitGlyph(
              glyph: icon,
              photo: photo,
              fill: 72,
              frame: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              color: color,
              size: 32,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            empty ? context.l10n.name_hint : name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              height: 1.2,
              color: empty ? context.tokens.muted : context.colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class CoverClarity extends StatelessWidget {
  const CoverClarity({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  final int value;
  final Color color;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(LucideIcons.focus, size: 16, color: context.tokens.muted),
          const SizedBox(width: 10),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor: color,
                thumbColor: color,
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: value.toDouble(),
                min: 10,
                max: 100,
                onChanged: (picked) => onChanged(picked.round()),
              ),
            ),
          ),
          SizedBox(
            width: 38,
            child: Text(
              '$value%',
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.tokens.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CoverPicker extends StatelessWidget {
  const CoverPicker({
    super.key,
    required this.path,
    required this.color,
    this.clarity = 100,
    this.spot = Alignment.center,
    this.onMoved,
    required this.onPick,
    required this.onRemove,
  });

  final String path;
  final Color color;
  final int clarity;
  final Alignment spot;
  final ValueChanged<Alignment>? onMoved;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final hasCover = path.isNotEmpty && File(path).existsSync();
    if (!hasCover) {
      return Semantics(
        button: true,
        child: GestureDetector(
          onTap: onPick,
          child: Container(
            height: 170,
            width: double.infinity,
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: context.colors.primary.withValues(alpha: 0.35),
                width: 1.4,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons.imagePlus,
                    size: 30, color: context.colors.primary),
                const SizedBox(height: 8),
                Text(
                  context.l10n.add_image,
                  style: TextStyle(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          SizedBox(
            height: onMoved == null ? 190 : 140,
            width: double.infinity,
            child: CoverMover(
              path: path,
              spot: spot,
              clarity: clarity,
              dim: 0.25,
              onMoved: onMoved,
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              children: [
                CoverActionButton(icon: LucideIcons.pencil,
                  label: context.l10n.edit,
                  onTap: onPick),
                const SizedBox(width: 8),
                CoverActionButton(icon: LucideIcons.trash2,
                  label: context.l10n.delete,
                  onTap: onRemove),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class IconPicker extends StatefulWidget {
  const IconPicker({
    super.key,
    required this.selected,
    required this.color,
    required this.onSelected,
    this.photo = '',
    required this.onPhoto,
  });

  final String selected;
  final Color color;
  final ValueChanged<String> onSelected;
  final String photo;
  final ValueChanged<String> onPhoto;

  @override
  State<IconPicker> createState() => _IconPickerState();
}

void revealCategory(ScrollController controller, GlobalKey chip) {
  final box = chip.currentContext?.findRenderObject();
  if (box == null || !controller.hasClients) return;
  final target = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0.5);
  controller.jumpTo(
      target.offset.clamp(0.0, controller.position.maxScrollExtent));
}

class _IconPickerState extends State<IconPicker> {
  final _cats = ScrollController();
  final _activeCat = GlobalKey();
  bool _emoji = false;
  late String _category;

  @override
  void initState() {
    super.initState();
    _emoji = HabitEmojis.isEmoji(widget.selected);
    _category = _emoji
        ? HabitEmojis.categoryOf(widget.selected)
        : HabitIcons.categoryOf(widget.selected);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => revealCategory(_cats, _activeCat));
  }

  @override
  void dispose() {
    _cats.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cats = _emoji
        ? HabitEmojis.categories.keys.toList()
        : HabitIcons.categories.keys.toList();
    if (!cats.contains(_category)) _category = cats.first;
    final glyphs = _emoji
        ? HabitEmojis.categories[_category]!
        : HabitIcons.categories[_category]!;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          context.watch<SettingsController>().isExpressStyle ? 16 : 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconPhotoField(
              photo: widget.photo,
              color: widget.color,
              onChanged: widget.onPhoto,
            ),
            const SizedBox(height: 14),
            _Segment2(
              left: context.l10n.icons_tab,
              right: context.l10n.emojis_tab,
              rightActive: _emoji,
              onChanged: (v) => setState(() => _emoji = v),
            ),
            if (_emoji) ...[
              const SizedBox(height: 12),
              CustomEmojiField(
                selected: widget.selected,
                color: widget.color,
                onPicked: widget.onSelected,
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              height: 32,
              child: ListView(
                controller: _cats,
                cacheExtent: 2000,
                scrollDirection: Axis.horizontal,
                children: [
                  for (final cat in cats)
                    Padding(
                      key: _category == cat ? _activeCat : null,
                      padding: const EdgeInsets.only(right: 8),
                      child: Semantics(
                        button: true,
                        selected: _category == cat,
                        child: GestureDetector(
                          onTap: () => setState(() => _category = cat),
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: _category == cat
                                  ? context.colors.primary
                                  : context.colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _category == cat
                                    ? context.colors.onPrimary
                                    : context.tokens.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                const columns = 7;
                const gap = 10.0;
                final cell =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final glyph in glyphs)
                      _GlyphTile(
                        glyph: glyph,
                        size: cell,
                        selected: widget.photo.isEmpty && widget.selected == glyph,
                        color: widget.color,
                        onTap: () => widget.onSelected(glyph),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Segment2 extends StatelessWidget {
  const _Segment2({
    required this.left,
    required this.right,
    required this.rightActive,
    required this.onChanged,
  });

  final String left;
  final String right;
  final bool rightActive;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    Widget seg(String label, bool active, VoidCallback onTap) => Expanded(
          child: Semantics(
            button: true,
            selected: active,
            child: GestureDetector(
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active ? scheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: active ? scheme.onPrimary : context.tokens.muted,
                  ),
                ),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          seg(left, !rightActive, () => onChanged(false)),
          seg(right, rightActive, () => onChanged(true)),
        ],
      ),
    );
  }
}

class _GlyphTile extends StatelessWidget {
  const _GlyphTile({
    required this.glyph,
    required this.size,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String glyph;
  final double size;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final express = context.watch<SettingsController>().isExpressStyle;
    return Semantics(
      button: true,
      selected: selected,
      label: glyph,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: 0.16)
                : (isDark && !express
                    ? const Color(0xFF222222)
                    : context.colors.surfaceContainerHighest),
            borderRadius: BorderRadius.circular(12),
            border: selected ? Border.all(color: color, width: 1.6) : null,
          ),
          child: HabitGlyph(
            glyph: glyph,
            size: size * 0.5,
            color: selected ? color : context.tokens.muted,
          ),
        ),
      ),
    );
  }
}

class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final String selected;
  final ValueChanged<String> onSelected;

  Future<void> _create(BuildContext context) async {
    final result = await showModalBottomSheet<Category>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const CategoryEditorSheet(),
    );
    if (result == null || !context.mounted) return;
    onSelected(await addCategory(context, result));
  }

  Future<void> _editOrDelete(BuildContext context, Category category) async {
    final controller = context.read<CategoriesController>();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(LucideIcons.pencil, color: context.colors.onSurface),
              title: Text(
                context.l10n.edit,
                style: sheetOptionStyle(sheetContext),
              ),
              onTap: () => Navigator.of(sheetContext).pop('edit'),
            ),
            ListTile(
              leading: Icon(LucideIcons.arrowUpDown,
                  color: context.colors.onSurface),
              title: Text(
                context.l10n.reorder,
                style: sheetOptionStyle(sheetContext),
              ),
              onTap: () => Navigator.of(sheetContext).pop('reorder'),
            ),
            ListTile(
              leading: Icon(LucideIcons.trash2, color: context.tokens.danger),
              title: Text(
                context.l10n.delete,
                style: sheetOptionStyle(
                  sheetContext,
                  color: context.tokens.danger,
                ),
              ),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == 'reorder') {
      if (context.mounted) await showCategoryOrderSheet(context);
    } else if (action == 'delete') {
      await controller.remove(category.id);
      if (selected == category.name) onSelected('');
    } else if (action == 'edit') {
      if (!context.mounted) return;
      final result = await showModalBottomSheet<Category>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => CategoryEditorSheet(initial: category),
      );
      if (result == null || !context.mounted) return;
      await saveCategory(context, category, result);
      if (selected == category.name) onSelected(result.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<CategoriesController>().categories;
    final express = context.watch<SettingsController>().isExpressStyle;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final category in categories)
          Semantics(
            button: true,
            selected: selected == category.name,
            child: GestureDetector(
              onTap: () =>
                  onSelected(selected == category.name ? '' : category.name),
              onLongPress: () => _editOrDelete(context, category),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: selected == category.name
                      ? category.color
                      : context.colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CategoryIcons.resolve(category.icon),
                      size: 14,
                      color: selected == category.name
                          ? Colors.white
                          : category.color,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      context.categoryLabel(category.name),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: selected == category.name
                            ? Colors.white
                            : context.tokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Semantics(
          button: true,
          child: GestureDetector(
            onTap: () => _create(context),
            child: Container(
              padding: express
                  ? const EdgeInsets.symmetric(horizontal: 12.8, vertical: 8.8)
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: context.colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: context.colors.primary.withValues(alpha: 0.5),
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.plus, size: 14, color: context.colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    context.l10n.add_category,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: context.colors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
