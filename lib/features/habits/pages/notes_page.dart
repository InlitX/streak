import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_theme.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_button.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/minimal/minimal_type.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/core/widgets/entrance.dart';
import 'package:streak/core/widgets/glass.dart';
import 'package:streak/core/widgets/photo_deck.dart';
import 'package:streak/core/widgets/stacked_corners.dart';
import 'package:streak/features/habits/data/habit_note.dart';
import 'package:streak/features/habits/pages/note_editor_page.dart';
import 'package:streak/features/habits/state/notes_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/habits/widgets/note_widgets.dart';

const _entrance = Duration(milliseconds: 340);

class NotesPage extends StatelessWidget {
  const NotesPage({
    super.key,
    required this.habitId,
    required this.date,
    required this.accent,
  });

  final String habitId;
  final DateTime date;
  final Color accent;

  void _add(BuildContext context) => AppNavigator.push(
        NoteEditorPage(
          habitId: habitId,
          dayKey: date.dayKey,
          accent: accent,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final notes = context.watch<NotesController>().forDay(habitId, date.dayKey);
    final locale = Localizations.localeOf(context).toString();

    final style = context.watch<SettingsController>();
    final express = style.isExpressStyle;
    final minimal = style.isMinimalStyle;
    final ink = AppTheme.adaptAccent(
      accent,
      Theme.of(context).brightness == Brightness.dark,
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: express ? 60 : (minimal ? 52 : null),
        leadingWidth: express ? 68 : null,
        leading: express
            ? Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Center(child: ExpressIconButton(
                  icon: LucideIcons.arrowLeft,
                  onPressed: () => AppNavigator.pop(),
                )),
              )
            : IconButton(
                icon: Icon(
                  minimal ? LucideIcons.chevronLeft : LucideIcons.arrowLeft,
                ),
                onPressed: () => AppNavigator.pop(),
              ),
        title: express || minimal
            ? null
            : Row(
                children: [
                  Icon(LucideIcons.notebookPen, size: 20, color: accent),
                  const SizedBox(width: 10),
                  Flexible(child: Text(context.l10n.notes)),
                ],
              ),
        actions: [
          if (express)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: ExpressIconButton(
                icon: LucideIcons.plus,
                tint: accent,
                background: accent.withValues(alpha: 0.16),
                onPressed: () => _add(context),
              )),
            )
          else if (!minimal)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: GlassIconButton(
                icon: LucideIcons.plus,
                tooltip: context.l10n.add_note,
                onTap: () => _add(context),
              ),
            )
          else ...[
            IconButton(
              icon: const Icon(LucideIcons.plus),
              onPressed: () => _add(context),
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: express
                  ? const EdgeInsets.fromLTRB(18, 0, 18, 16)
                  : const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Entrance(
                delay: _entrance,
                child: express
                    ? ExpressHeadline(
                        title: DateFormat.yMMMMd(locale).format(date),
                        subtitle: context.l10n.notes_count(notes.length),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat.yMMMMd(locale).format(date),
                            style: minimal
                                ? MinimalType.display(
                                    26,
                                    color: context.colors.onSurface,
                                  )
                                : TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: context.colors.onSurface,
                                  ),
                          ),
                          SizedBox(height: minimal ? 6 : 3),
                          Text(
                            context.l10n.notes_count(notes.length),
                            style: minimal
                                ? MinimalType.label(
                                    color: context.tokens.muted,
                                  )
                                : TextStyle(
                                    fontSize: 13,
                                    color: context.tokens.muted,
                                  ),
                          ),
                        ],
                      ),
              ),
            ),
            Expanded(
              child: notes.isEmpty
                  ? Center(
                      child: Text(
                        context.l10n.notes_empty,
                        style: TextStyle(color: context.tokens.muted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: notes.length,
                      itemBuilder: (context, i) => Entrance(
                        key: ValueKey(notes[i].id),
                        index: i + 1,
                        delay: _entrance,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: NoteCard(
                            note: notes[i],
                            date: date,
                            accent: accent,
                            corners: stackedCorners(i, notes.length),
                          ),
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                height: 50,
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _add(context),
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: Text(
                    context.l10n.add_note,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: ink.withValues(alpha: 0.14),
                    foregroundColor: ink,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(express ? 25 : 16),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.date,
    required this.accent,
    this.corners,
    this.habitName = '',
  });

  final HabitNote note;
  final DateTime date;
  final Color accent;
  final BorderRadius? corners;
  final String habitName;

  Future<void> _menu(BuildContext context) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(LucideIcons.pencil, color: context.colors.onSurface),
              title: Text(context.l10n.edit, style: sheetOptionStyle(sheet)),
              onTap: () => Navigator.of(sheet).pop('edit'),
            ),
            ListTile(
              leading: Icon(LucideIcons.trash2, color: context.tokens.danger),
              title: Text(
                context.l10n.delete,
                style: sheetOptionStyle(sheet, color: context.tokens.danger),
              ),
              onTap: () => Navigator.of(sheet).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;

    if (action == 'edit') {
      AppNavigator.push(
        NoteEditorPage(
          habitId: note.habitId,
          dayKey: note.date,
          accent: accent,
          note: note,
        ),
      );
      return;
    }

    final confirmed = await showAppConfirmDialog(
      context,
      title: context.l10n.delete_note,
      message: note.title,
      confirmLabel: context.l10n.delete,
    );
    if (confirmed == true && context.mounted) {
      await context.read<NotesController>().remove(note.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final minimal = context.watch<SettingsController>().isMinimalStyle;
    final express = context.watch<SettingsController>().isExpressStyle;
    final badged = habitName.isNotEmpty;
    final color = noteTypeColor(context, note.type);
    final time = note.time;
    final tomorrow = date.isSameDay(AppClock.today().addDays(1));
    final label = time != null
        ? time.format(context)
        : (tomorrow ? context.l10n.tomorrow : '');

    return Container(
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(
        color: minimal
            ? context.colors.surfaceContainer
            : express
            ? expressSurface(context)
            : context.colors.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: corners ??
            BorderRadius.circular(express ? 22 : (minimal ? 20 : 16)),
        border: express ? expressHairline(context) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: minimal ? 18 : 17),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badged) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          habitName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: minimal
                              ? MinimalType.label(color: accent, size: 12)
                              : TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      NoteTypeBadge(type: note.type),
                    ],
                  ),
                  const SizedBox(height: 5),
                ],
                if (label.isNotEmpty) ...[
                  Row(
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: context.tokens.muted,
                        ),
                      ),
                      const Spacer(),
                      if (!badged) NoteTypeBadge(type: note.type),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        note.title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                          color: context.colors.onSurface,
                        ),
                      ),
                    ),
                    if (label.isEmpty && !badged) ...[
                      const SizedBox(width: 10),
                      NoteTypeBadge(type: note.type),
                    ],
                  ],
                ),
                if (note.body.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    note.body,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: context.tokens.muted,
                    ),
                  ),
                ],
                if (note.photos.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  PhotoDeck(shots: notePhotoShots(context, note), size: 64),
                ],
              ],
            ),
            ),
          ),
          IconButton(
            style: IconButton.styleFrom(
                    fixedSize: const Size.square(44),
                    minimumSize: Size.zero,
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
            icon: Icon(
              LucideIcons.ellipsisVertical,
              size: 18,
              color: context.tokens.muted,
            ),
            onPressed: () => _menu(context),
          ),
        ],
      ),
    );
  }
}
