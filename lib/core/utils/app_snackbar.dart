import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/utils/responsive.dart';

enum _Kind { success, error, info, warning }

class AppSnackbar {
  const AppSnackbar._();

  static void success(
    BuildContext context,
    String message, {
    Duration? duration,
    bool sticky = false,
  }) =>
      _show(
        context,
        message,
        _Kind.success,
        duration: duration,
        sticky: sticky,
      );

  static void action(
    BuildContext context,
    String message, {
    required String label,
    required VoidCallback onPressed,
    Duration? duration,
  }) =>
      _show(
        context,
        message,
        _Kind.info,
        label: label,
        onPressed: onPressed,
        duration: duration,
      );

  static void error(BuildContext context, String message) =>
      _show(context, message, _Kind.error);

  static void info(
    BuildContext context,
    String message, {
    VoidCallback? onTap,
    bool sticky = false,
  }) =>
      _show(context, message, _Kind.info, onTap: onTap, sticky: sticky);

  static void warning(BuildContext context, String message) =>
      _show(context, message, _Kind.warning);

  static void _show(
    BuildContext context,
    String message,
    _Kind kind, {
    String? label,
    VoidCallback? onPressed,
    VoidCallback? onTap,
    Duration? duration,
    bool sticky = false,
  }) {
    final tokens = context.tokens;
    final wide = hasSideRail(context);
    final (color, icon) = switch (kind) {
      _Kind.success => (tokens.success, LucideIcons.circleCheck),
      _Kind.error => (tokens.danger, LucideIcons.circleX),
      _Kind.info => (tokens.info, LucideIcons.info),
      _Kind.warning => (tokens.warning, LucideIcons.triangleAlert),
    };

    final ink = color.ink;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          dismissDirection: DismissDirection.horizontal,
          content: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap == null
                ? null
                : () {
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    onTap();
                  },
            onVerticalDragEnd: (details) {
              if ((details.primaryVelocity ?? 0) > 120) {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
              }
            },
            child: Row(
            children: [
              Icon(icon, color: ink, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (sticky)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      ScaffoldMessenger.of(context).hideCurrentSnackBar(),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Icon(LucideIcons.x, color: ink, size: 20),
                  ),
                ),
            ],
          ),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          width: wide ? paneWidth : null,
          margin: wide ? null : const EdgeInsets.all(16),
          duration: sticky
              ? const Duration(days: 1)
              : duration ?? Duration(milliseconds: label == null ? 3000 : 2500),
          persist: false,
          action: label == null
              ? null
              : SnackBarAction(
                  label: label,
                  textColor: ink,
                  onPressed: onPressed ?? () {},
                ),
        ),
      );
  }
}
