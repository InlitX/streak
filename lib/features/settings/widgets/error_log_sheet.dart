import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/utils/share_origin.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/services/error_log.dart';

Future<void> showErrorLogSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      builder: (_) => const _ErrorLogSheet(),
    );

class _ErrorLogSheet extends StatelessWidget {
  const _ErrorLogSheet();

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: ErrorLog.text));
    AppSnackbar.success(context, context.l10n.message_copied);
  }

  Future<void> _share(BuildContext context) async {
    try {
      await Share.share(
        ErrorLog.text,
        sharePositionOrigin: shareOrigin(context),
      );
    } catch (_) {
      if (context.mounted) AppSnackbar.error(context, context.l10n.share_failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.error_log,
                    style: sheetTitleStyle(context),
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.copy_message,
                  icon: const Icon(LucideIcons.copy, size: 20),
                  onPressed: () => _copy(context),
                ),
                IconButton(
                  tooltip: context.l10n.clear,
                  icon: const Icon(LucideIcons.eraser, size: 20),
                  onPressed: () {
                    ErrorLog.clear();
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              context.l10n.error_log_body,
              style: sheetBodyStyle(context, size: 13),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: SelectableText(
                    ErrorLog.text,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      height: 1.45,
                      color: context.tokens.muted,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Builder(
              builder: (context) => FilledButton.icon(
                onPressed: () => _share(context),
                icon: const Icon(LucideIcons.share2, size: 18),
                label: Text(
                  context.l10n.share,
                  style: sheetActionStyle(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
