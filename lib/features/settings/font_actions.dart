import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/settings/widgets/minimal_settings_widgets.dart';

int _fontIndex(SettingsController settings) => !settings.systemFont
    ? 0
    : settings.customFont.isEmpty
    ? 1
    : 2;

String fontLabel(BuildContext context, SettingsController settings) => [
  context.l10n.font_app,
  context.l10n.font_device,
  context.l10n.font_own_short,
][_fontIndex(settings)];

Future<void> pickAppFont(BuildContext context) {
  final settings = context.read<SettingsController>();
  final l10n = context.l10n;
  return showOptionSheet(
    context,
    title: l10n.font_file,
    options: [l10n.font_app, l10n.font_device, l10n.font_own],
    index: _fontIndex(settings),
    onSelected: (i) async {
      if (i == 2) return _pick(settings);
      await _useFile(settings, '');
      await settings.setSystemFont(i == 1);
    },
  );
}

Future<void> _pick(SettingsController settings) async {
  final result = await FilePicker.platform.pickFiles(type: FileType.any);
  final path = result?.files.single.path;
  if (path == null) return;
  final ext = path.toLowerCase().split('.').last;
  if (ext != 'ttf' && ext != 'otf') return;
  final dir = Directory(
    '${(await appDataDir()).path}${Platform.pathSeparator}fonts',
  );
  await dir.create(recursive: true);
  final copy = await File(path).copy(
    '${dir.path}${Platform.pathSeparator}'
    'font_${DateTime.now().millisecondsSinceEpoch}.$ext',
  );
  await _useFile(settings, copy.path);
  await settings.setSystemFont(true);
}

Future<void> _useFile(SettingsController settings, String path) async {
  final old = settings.customFont;
  if (old == path) return;
  await settings.setCustomFont(path);
  if (old.isEmpty) return;
  try {
    final file = File(old);
    if (file.existsSync()) await file.delete();
  } catch (_) {}
}
