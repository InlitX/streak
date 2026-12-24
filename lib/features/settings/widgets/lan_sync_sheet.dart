import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/services/lan_sync.dart';

Future<void> showLanSyncSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => _LanSyncSheet(parentContext: context),
  );
}

class _LanSyncSheet extends StatefulWidget {
  const _LanSyncSheet({required this.parentContext});

  final BuildContext parentContext;

  @override
  State<_LanSyncSheet> createState() => _LanSyncSheetState();
}

class _LanSyncSheetState extends State<_LanSyncSheet> {
  List<String> _ips = const [];

  @override
  void initState() {
    super.initState();
    _loadIps();
    if (LanSync.enabled && LanSync.peers.isEmpty) {
      LanSync.scanSubnet();
    }
  }

  Future<void> _loadIps() async {
    final ips = await LanSync.localIpAddresses();
    if (mounted) setState(() => _ips = ips);
  }

  Future<void> _editSyncKey() async {
    final controller = TextEditingController(text: LanSync.syncKey);
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Sync code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the same code on every device you want to keep in sync.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'e.g. ABCD-1234',
              ),
              onSubmitted: (v) => Navigator.of(dialog).pop(v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.of(dialog).pop();
              await LanSync.regenerateKey();
            },
            child: const Text('New code'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && result.trim().isNotEmpty) {
      await LanSync.setSyncKey(result);
    }
  }

  Future<void> _addPeerDialog() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Add device by IP'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Type the IP address shown on your other device (e.g. 192.168.1.42).',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                hintText: '192.168.1.42:${LanSync.defaultPort}',
              ),
              onSubmitted: (v) => Navigator.of(dialog).pop(v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result.trim().isEmpty) return;
    final ok = await LanSync.addManualPeer(result);
    if (!mounted) return;
    if (!ok && widget.parentContext.mounted) {
      AppSnackbar.error(widget.parentContext, 'Enter a valid IP address');
    }
  }

  IconData _platformIcon(String platform) => switch (platform.toLowerCase()) {
        'ios' || 'android' => LucideIcons.smartphone,
        'windows' || 'macos' || 'linux' => LucideIcons.laptop,
        _ => LucideIcons.monitor,
      };

  String _peerSubtitle(BuildContext context, LanPeer peer) {
    final locale = Localizations.localeOf(context).toString();
    if (peer.lastSyncedAt != null) {
      final time = DateFormat.Hm(locale).format(peer.lastSyncedAt!);
      return '${peer.address}  ·  ${peer.online ? 'Synced $time' : 'Last $time'}';
    }
    if (peer.lastError != null) {
      return '${peer.address}  ·  ${peer.lastError}';
    }
    return peer.online ? '${peer.address}  ·  Connected' : peer.address;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: LanSync.state,
        builder: (sheetContext, _) {
          final enabled = LanSync.enabled;
          final peers = LanSync.peers;
          final localAddress = _ips.isEmpty
              ? 'Waiting for Wi-Fi…'
              : _ips.map((ip) => '$ip:${LanSync.port}').join(', ');

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SheetTitle(
                  'Wi-Fi sync',
                  subtitle:
                      'Keep your devices in sync directly over the same Wi-Fi network without exporting backups.',
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    LucideIcons.wifi,
                    color: context.tokens.muted,
                  ),
                  title: Text(
                    'Sync over Wi-Fi',
                    style: sheetOptionStyle(sheetContext, size: 15),
                  ),
                  subtitle: Text(
                    enabled
                        ? 'Listening on port ${LanSync.port}'
                        : 'Off',
                  ),
                  value: enabled,
                  onChanged: (value) async {
                    await LanSync.setEnabled(value);
                    if (value) await _loadIps();
                  },
                ),
                if (enabled) ...[
                  const Divider(height: 20),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      LucideIcons.key,
                      color: context.tokens.muted,
                    ),
                    title: Text(
                      'Sync code',
                      style: sheetOptionStyle(sheetContext, size: 15),
                    ),
                    subtitle: Text(
                      LanSync.syncKey,
                      style: sheetHeadingStyle(sheetContext, size: 15),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Copy code',
                          icon: const Icon(LucideIcons.copy, size: 18),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: LanSync.syncKey),
                            );
                            if (widget.parentContext.mounted) {
                              AppSnackbar.success(
                                widget.parentContext,
                                'Sync code copied',
                              );
                            }
                          },
                        ),
                        TextButton(
                          onPressed: _editSyncKey,
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      LucideIcons.radio,
                      color: context.tokens.muted,
                    ),
                    title: Text(
                      'This device (${LanSync.deviceName})',
                      style: sheetOptionStyle(sheetContext, size: 15),
                    ),
                    subtitle: Text(localAddress),
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Devices',
                          style: sheetLabelStyle(sheetContext),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: LanSync.isScanning
                            ? null
                            : () => LanSync.scanSubnet(),
                        icon: const Icon(LucideIcons.refreshCw, size: 15),
                        label: Text(
                          LanSync.isScanning ? 'Scanning…' : 'Find devices',
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _addPeerDialog,
                        icon: const Icon(LucideIcons.plus, size: 15),
                        label: const Text('Add IP'),
                      ),
                    ],
                  ),
                  if (peers.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No devices connected yet. Turn on Wi-Fi sync on your other device with the same sync code, then tap Find devices.',
                        style: sheetBodyStyle(sheetContext),
                      ),
                    )
                  else
                    for (final peer in peers)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          _platformIcon(peer.platform),
                          color: peer.online
                              ? context.tokens.success
                              : context.tokens.muted,
                        ),
                        title: Text(
                          peer.name,
                          style: sheetOptionStyle(sheetContext, size: 15),
                        ),
                        subtitle: Text(_peerSubtitle(context, peer)),
                        trailing: peer.saved
                            ? IconButton(
                                tooltip: 'Remove device',
                                icon: const Icon(LucideIcons.trash, size: 18),
                                onPressed: () => LanSync.removePeer(peer),
                              )
                            : Icon(
                                peer.online
                                    ? LucideIcons.check
                                    : LucideIcons.x,
                                size: 16,
                                color: peer.online
                                    ? context.tokens.success
                                    : context.tokens.muted,
                              ),
                      ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: LanSync.isSyncing
                          ? null
                          : () async {
                              await LanSync.syncAll();
                              if (!sheetContext.mounted ||
                                  !widget.parentContext.mounted) {
                                return;
                              }
                              final err = LanSync.lastError;
                              if (err != null) {
                                AppSnackbar.warning(
                                  widget.parentContext,
                                  err,
                                );
                              } else if (LanSync.peers.isNotEmpty) {
                                AppSnackbar.success(
                                  widget.parentContext,
                                  'Wi-Fi sync complete',
                                );
                              }
                            },
                      icon: const Icon(LucideIcons.refreshCw, size: 16),
                      label: Text(
                        LanSync.isSyncing ? 'Syncing…' : 'Sync now',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
