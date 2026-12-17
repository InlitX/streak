import 'package:flutter/material.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/widgets/sheet_type.dart';

class SheetAction extends StatelessWidget {
  const SheetAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
    this.accent,
    this.trailing,
    this.highlighted = false,
    this.inset = 14,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;
  final Color? accent;
  final IconData? trailing;
  final bool highlighted;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? context.colors.primary;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: inset, vertical: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: highlighted
                  ? Border.all(color: color.withValues(alpha: 0.7), width: 1.4)
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: highlighted ? color : context.colors.onSurface,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: sheetOptionStyle(context, selected: highlighted),
                  ),
                ),
                if (badge != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge!,
                      style: sheetActionStyle(context, size: 12, color: color),
                    ),
                  ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Icon(trailing, size: 18, color: context.tokens.muted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
