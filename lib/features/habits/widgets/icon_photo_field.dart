import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/icons/habit_glyph.dart';
import 'package:streak/core/widgets/cover_image.dart';
import 'package:streak/features/habits/pages/icon_crop_page.dart';

class IconPhotoField extends StatelessWidget {
  const IconPhotoField({
    super.key,
    required this.photo,
    required this.color,
    required this.onChanged,
  });

  final String photo;
  final Color color;
  final ValueChanged<String> onChanged;

  Future<void> _pick(BuildContext context) async {
    final picked = await pickIconPhoto(context);
    if (picked != null && context.mounted) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final has = CoverImage.exists(photo);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _pick(context),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: has
                        ? HabitGlyph(glyph: '', photo: photo, fill: 44, size: 22)
                        : Icon(LucideIcons.imagePlus, size: 20, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          has ? context.l10n.change_photo : context.l10n.icon_photo,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          context.l10n.icon_photo_sub,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.tokens.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (photo.isNotEmpty)
          IconButton(
            tooltip: context.l10n.remove_photo,
            icon: Icon(LucideIcons.trash2, size: 18, color: context.tokens.muted),
            onPressed: () => onChanged(''),
          ),
      ],
    );
  }
}
