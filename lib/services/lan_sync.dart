import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/utils/cover_storage.dart';
import 'package:streak/services/backup_service.dart';
import 'package:streak/services/folder_sync.dart';

class LanPeer {
  const LanPeer({
    required this.id,
    required this.name,
    required this.platform,
    required this.host,
    required this.port,
    this.saved = false,
    this.online = false,
    this.lastSeenAt,
    this.lastSyncedAt,
    this.lastError,
  });

  final String id;
  final String name;
  final String platform;
  final String host;
  final int port;
  final bool saved;
  final bool online;
  final DateTime? lastSeenAt;
  final DateTime? lastSyncedAt;
  final String? lastError;

  String get address => '$host:$port';

  LanPeer copyWith({
    String? id,
    String? name,
    String? platform,
    String? host,
    int? port,
    bool? saved,
    bool? online,
    DateTime? lastSeenAt,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) =>
      LanPeer(
        id: id ?? this.id,
        name: name ?? this.name,
        platform: platform ?? this.platform,
        host: host ?? this.host,
        port: port ?? this.port,
        saved: saved ?? this.saved,
        online: online ?? this.online,
        lastSeenAt: lastSeenAt ?? this.lastSeenAt,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );
}

class LanSyncState extends ChangeNotifier {
  void emit() => notifyListeners();
}

class LanSync {
  const LanSync._();

  static const int defaultPort = 45455;
  static const int discoveryPort = 45454;

  static const _enabledKey = 'lanSyncEnabled';
  static const _keySetting = 'lanSyncKey';
  static const _peersKey = 'lanSyncPeers';
  static const _nameKey = 'lanSyncDeviceName';

  static const _multicastGroup = '239.255.77.88';
  static const _filesPrefix = 'files/';
  static const _pushDelay = Duration(milliseconds: 1200);
  static const _pollEvery = Duration(seconds: 10);
  static const _beaconEvery = Duration(seconds: 25);
  static const _maxPayloadBytes = 25 * 1024 * 1024;
  static const _httpTimeout = Duration(seconds: 5);
  static const _probeTimeout = Duration(milliseconds: 450);

  static final LanSyncState state = LanSyncState();

  static bool get supported => !Platform.isAndroid;

  static bool get enabled =>
      supported && LocalStore.setting(_enabledKey, false);

  static String get syncKey {
    final saved = LocalStore.setting(_keySetting, '');
    if (saved.isNotEmpty) return saved;
    final made = _generateKey();
    unawaited(LocalStore.writeSetting(_keySetting, made));
    return made;
  }

  static String get deviceName {
    final saved = LocalStore.setting(_nameKey, '');
    if (saved.isNotEmpty) return saved;
    try {
      final host = Platform.localHostname.trim();
      if (host.isNotEmpty) return host;
    } catch (_) {}
    return Platform.operatingSystem;
  }

  static int get port => _serverPort;

  static bool get isRunning => _server != null;
  static bool get isSyncing => _syncing;
  static bool get isScanning => _scanning;
  static DateTime? get lastSyncedAt => _lastSyncedAt;
  static String? get lastError => _lastError;

  static List<LanPeer> get peers => _peers.values.toList()
    ..sort((a, b) {
      if (a.online != b.online) return a.online ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

  static Future<void> Function() _reload = () async {};
  static HttpServer? _server;
  static RawDatagramSocket? _udp;
  static int _serverPort = defaultPort;
  static Timer? _pushTimer;
  static Timer? _pollTimer;
  static Timer? _beaconTimer;
  static bool _active = false;
  static bool _dirty = false;
  static bool _syncing = false;
  static bool _scanning = false;
  static DateTime? _lastSyncedAt;
  static String? _lastError;
  static Future<void> _serial = Future.value();
  static final Map<String, LanPeer> _peers = {};

  static void start({required Future<void> Function() reload}) {
    _reload = reload;
    if (!supported) return;
    _loadSavedPeers();
    resume();
  }

  static void resume() {
    _active = true;
    if (!enabled) return;
    unawaited(_ensureStarted().then((_) => syncAll()));
  }

  static Future<void> pause() async {
    _active = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _pushTimer?.cancel();
    _pushTimer = null;
    if (_dirty && enabled) {
      _dirty = false;
      await syncAll();
    }
  }

  static void stop() {
    _active = false;
    _pushTimer?.cancel();
    _pushTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _beaconTimer?.cancel();
    _beaconTimer = null;
    unawaited(_stopSockets());
  }

  static void changed() {
    if (!enabled) return;
    _dirty = true;
    _pushTimer?.cancel();
    _pushTimer = Timer(_pushDelay, () {
      _dirty = false;
      unawaited(_pushNow());
    });
  }

  static Future<void> setEnabled(bool value) async {
    if (!supported) return;
    if (value && LocalStore.setting(_keySetting, '').isEmpty) {
      await LocalStore.writeSetting(_keySetting, _generateKey());
    }
    await LocalStore.writeSetting(_enabledKey, value);
    _lastError = null;
    if (value) {
      _loadSavedPeers();
      await _ensureStarted();
      unawaited(scanSubnet().then((_) => syncAll()));
    } else {
      await _stopSockets();
      _pollTimer?.cancel();
      _pollTimer = null;
      _beaconTimer?.cancel();
      _beaconTimer = null;
      _pushTimer?.cancel();
      _pushTimer = null;
      _peers.clear();
    }
    state.emit();
  }

  static Future<void> setSyncKey(String raw) async {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return;
    await LocalStore.writeSetting(_keySetting, cleaned);
    _lastError = null;
    for (final entry in _peers.entries.toList()) {
      _peers[entry.key] = entry.value.copyWith(online: false, clearError: true);
    }
    state.emit();
    if (enabled) {
      await _broadcastBeacon(requestSync: true);
      await syncAll();
    }
  }

  static Future<void> regenerateKey() => setSyncKey(_generateKey());

  static Future<void> setDeviceName(String raw) async {
    final cleaned = raw.trim();
    await LocalStore.writeSetting(_nameKey, cleaned);
    state.emit();
    if (enabled) unawaited(_broadcastBeacon());
  }

  static Future<bool> addManualPeer(String raw) async {
    final parsed = _parseAddress(raw);
    if (parsed == null) return false;
    final (host, port) = parsed;
    final saved = _savedAddresses().toSet();
    final address = '$host:$port';
    saved.add(address);
    await LocalStore.writeSetting(_peersKey, saved.toList());
    final existing = _findByAddress(host, port);
    if (existing == null) {
      _peers[address] = LanPeer(
        id: address,
        name: address,
        platform: 'unknown',
        host: host,
        port: port,
        saved: true,
      );
    } else {
      _peers[existing.id] = existing.copyWith(saved: true);
    }
    state.emit();
    if (enabled) {
      await _ensureStarted();
      await syncAll();
    }
    return true;
  }

  static Future<void> removePeer(LanPeer peer) async {
    final saved = _savedAddresses().toSet()..remove(peer.address);
    await LocalStore.writeSetting(_peersKey, saved.toList());
    _peers.remove(peer.id);
    state.emit();
  }

  static Future<List<String>> localIpAddresses() async {
    if (!supported) return const [];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      final ips = <String>[];
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && _isPrivateLanIp(addr.address)) {
            ips.add(addr.address);
          }
        }
      }
      if (ips.isNotEmpty) return ips.toSet().toList();
      return [
        for (final iface in interfaces)
          for (final addr in iface.addresses)
            if (!addr.isLoopback) addr.address,
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<int> scanSubnet() async {
    if (!enabled || _scanning) return 0;
    _scanning = true;
    state.emit();
    var found = 0;
    try {
      await _ensureStarted();
      unawaited(_broadcastBeacon(requestSync: true));
      final ips = await localIpAddresses();
      final own = ips.toSet();
      final prefixes = <String>{};
      for (final ip in ips) {
        if (!_isPrivateLanIp(ip)) continue;
        final parts = ip.split('.');
        if (parts.length == 4) {
          prefixes.add('${parts[0]}.${parts[1]}.${parts[2]}');
        }
      }
      final targets = <String>[];
      for (final prefix in prefixes) {
        for (var i = 1; i <= 254; i++) {
          final candidate = '$prefix.$i';
          if (!own.contains(candidate)) targets.add(candidate);
        }
      }
      const batchSize = 48;
      for (var i = 0; i < targets.length; i += batchSize) {
        if (!enabled) break;
        final batch = targets.sublist(i, min(i + batchSize, targets.length));
        final hits = await Future.wait(
          batch.map((host) => _probePeer(host, defaultPort)),
        );
        for (final hit in hits) {
          if (hit != null) found++;
        }
      }
      if (found > 0) await syncAll();
    } catch (e) {
      debugPrint('Wi-Fi scan failed: $e');
    } finally {
      _scanning = false;
      state.emit();
    }
    return found;
  }

  static Future<void> syncAll() async {
    if (!enabled) return;
    if (_syncing) return;
    _syncing = true;
    state.emit();
    try {
      await _ensureStarted();
      _loadSavedPeers();
      unawaited(_broadcastBeacon());
      final list = _peers.values.toList();
      if (list.isEmpty) {
        _lastError = null;
        return;
      }
      var anyError = false;
      String? lastErr;
      for (final peer in list) {
        final ok = await _enqueue(() => _syncWithPeer(peer));
        if (!ok) {
          anyError = true;
          lastErr = _peers[peer.id]?.lastError;
        }
      }
      if (!anyError) {
        _lastSyncedAt = DateTime.now();
        _lastError = null;
      } else if (_peers.values.any((p) => p.online)) {
        _lastSyncedAt = DateTime.now();
        _lastError = null;
      } else {
        _lastError = lastErr;
      }
    } finally {
      _syncing = false;
      state.emit();
    }
  }

  static Future<void> _pushNow() async {
    if (!enabled) return;
    await _broadcastBeacon(requestSync: true);
    await syncAll();
  }

  static Future<void> _ensureStarted() async {
    if (!enabled) return;
    if (_server == null) {
      try {
        final server = await HttpServer.bind(
          InternetAddress.anyIPv4,
          defaultPort,
          shared: true,
        );
        _server = server;
        _serverPort = server.port;
        unawaited(_serve(server));
      } catch (_) {
        try {
          final server = await HttpServer.bind(
            InternetAddress.anyIPv4,
            0,
            shared: true,
          );
          _server = server;
          _serverPort = server.port;
          unawaited(_serve(server));
        } catch (e) {
          _lastError = 'Could not start Wi-Fi listener: $e';
          debugPrint(_lastError);
        }
      }
    }
    if (_udp == null) {
      try {
        final socket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          discoveryPort,
          reuseAddress: true,
        );
        socket.broadcastEnabled = true;
        try {
          socket.joinMulticast(InternetAddress(_multicastGroup));
        } catch (_) {}
        _udp = socket;
        socket.listen(
          (event) {
            if (event == RawSocketEvent.read) {
              _onDatagram(socket.receive());
            }
          },
          onError: (_) {},
          onDone: () {
            if (identical(_udp, socket)) _udp = null;
          },
        );
      } catch (e) {
        debugPrint('UDP discovery unavailable: $e');
      }
    }
    if (_active) {
      _pollTimer ??= Timer.periodic(_pollEvery, (_) => unawaited(syncAll()));
      _beaconTimer ??=
          Timer.periodic(_beaconEvery, (_) => unawaited(_broadcastBeacon()));
    }
    state.emit();
  }

  static Future<void> _stopSockets() async {
    final server = _server;
    _server = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
    final udp = _udp;
    _udp = null;
    if (udp != null) {
      try {
        udp.close();
      } catch (_) {}
    }
  }

  static Future<void> _serve(HttpServer server) async {
    try {
      await for (final request in server) {
        unawaited(_handleRequest(request));
      }
    } catch (e) {
      debugPrint('Wi-Fi server stopped: $e');
    }
  }

  static Future<void> _handleRequest(HttpRequest request) async {
    try {
      final auth = request.headers.value('x-streak-auth') ?? '';
      if (!_sameToken(auth, _authToken())) {
        request.response.statusCode = HttpStatus.unauthorized;
        await request.response.close();
        return;
      }

      final path = request.uri.path;
      final remoteIp = request.connectionInfo?.remoteAddress.address ?? '';
      _recordHeaderPeer(request.headers, remoteIp);

      if (request.method == 'GET' && path == '/status') {
        final body = jsonEncode({
          'app': 'streak',
          'device': LocalStore.deviceId,
          'name': deviceName,
          'platform': Platform.operatingSystem,
          'port': _serverPort,
        });
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(body);
        await request.response.close();
        return;
      }

      if (request.method == 'GET' && path == '/state') {
        final json = await _enqueue(_exportJson);
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..headers.set('x-streak-device', LocalStore.deviceId)
          ..headers.set('x-streak-name', Uri.encodeComponent(deviceName))
          ..headers.set('x-streak-platform', Platform.operatingSystem)
          ..write(json);
        await request.response.close();
        return;
      }

      if (request.method == 'POST' && path == '/sync') {
        final raw = await _readBody(request);
        final peerPort =
            int.tryParse(request.headers.value('x-streak-port') ?? '');
        final responseJson = await _enqueue(() async {
          if (raw != null && raw.isNotEmpty) {
            await _absorbJson(
              raw,
              peerHost: remoteIp,
              peerPort: peerPort,
            );
          }
          return _exportJson();
        });
        _lastSyncedAt = DateTime.now();
        _lastError = null;
        state.emit();
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..headers.set('x-streak-device', LocalStore.deviceId)
          ..headers.set('x-streak-name', Uri.encodeComponent(deviceName))
          ..headers.set('x-streak-platform', Platform.operatingSystem)
          ..write(responseJson);
        await request.response.close();
        return;
      }

      if (request.method == 'GET' && path == '/asset') {
        final assetPath = request.uri.queryParameters['path'] ?? '';
        final file = await _resolveLocalAsset(assetPath);
        if (file == null || !file.existsSync()) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.ok;
        await file.openRead().pipe(request.response);
        return;
      }

      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    } catch (e) {
      debugPrint('Wi-Fi sync request failed: $e');
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  static Future<String?> _readBody(HttpRequest request) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request) {
      if (builder.length + chunk.length > _maxPayloadBytes) return null;
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  static void _recordHeaderPeer(HttpHeaders headers, String remoteIp) {
    if (remoteIp.isEmpty) return;
    final id = headers.value('x-streak-device')?.trim() ?? '';
    if (id.isEmpty || id == LocalStore.deviceId) return;
    final rawName = headers.value('x-streak-name')?.trim();
    final name = _decodeHeader(rawName);
    final platform = headers.value('x-streak-platform')?.trim();
    final port =
        int.tryParse(headers.value('x-streak-port') ?? '') ?? defaultPort;
    _upsertPeer(
      id: id,
      name: (name == null || name.isEmpty) ? remoteIp : name,
      platform: (platform == null || platform.isEmpty) ? 'unknown' : platform,
      host: remoteIp,
      port: port,
      online: true,
      synced: true,
    );
  }

  static void _onDatagram(Datagram? datagram) {
    if (datagram == null || !enabled) return;
    try {
      final decoded = jsonDecode(
        utf8.decode(datagram.data, allowMalformed: true),
      );
      if (decoded is! Map) return;
      if (decoded['app'] != 'streak') return;
      if (decoded['group'] != _groupTag()) return;
      final id = '${decoded['device'] ?? ''}'.trim();
      if (id.isEmpty || id == LocalStore.deviceId) return;
      final port = (decoded['port'] as num?)?.toInt() ?? defaultPort;
      final host = datagram.address.address;
      final name = '${decoded['name'] ?? host}'.trim();
      final platform = '${decoded['platform'] ?? 'unknown'}'.trim();
      final isNew = !_peers.containsKey(id);
      _upsertPeer(
        id: id,
        name: name.isEmpty ? host : name,
        platform: platform.isEmpty ? 'unknown' : platform,
        host: host,
        port: port,
        online: true,
      );
      final wantsSync = decoded['sync'] == true;
      if (isNew || wantsSync) {
        final peer = _peers[id];
        if (peer != null) {
          unawaited(_enqueue(() => _syncWithPeer(peer)));
        }
      }
    } catch (_) {}
  }

  static Future<void> _broadcastBeacon({bool requestSync = false}) async {
    final socket = _udp;
    if (socket == null || !enabled) return;
    final payload = utf8.encode(
      jsonEncode({
        'app': 'streak',
        'v': 1,
        'group': _groupTag(),
        'device': LocalStore.deviceId,
        'name': deviceName,
        'platform': Platform.operatingSystem,
        'port': _serverPort,
        if (requestSync) 'sync': true,
      }),
    );
    final targets = <String>{_multicastGroup, '255.255.255.255'};
    for (final ip in await localIpAddresses()) {
      final parts = ip.split('.');
      if (parts.length == 4) {
        targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
      }
    }
    for (final host in targets) {
      try {
        socket.send(payload, InternetAddress(host), discoveryPort);
      } catch (_) {}
    }
  }

  static Future<LanPeer?> _probePeer(String host, int port) async {
    final client = HttpClient()..connectionTimeout = _probeTimeout;
    try {
      final req = await client
          .getUrl(Uri.parse('http://$host:$port/status'))
          .timeout(_probeTimeout);
      req.headers.set('x-streak-auth', _authToken());
      final res = await req.close().timeout(_probeTimeout);
      if (res.statusCode != HttpStatus.ok) return null;
      final body = await utf8.decoder.bind(res).join().timeout(_probeTimeout);
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['app'] != 'streak') return null;
      final id = '${decoded['device'] ?? ''}'.trim();
      if (id.isEmpty || id == LocalStore.deviceId) return null;
      final actualPort = (decoded['port'] as num?)?.toInt() ?? port;
      final name = '${decoded['name'] ?? host}'.trim();
      final platform = '${decoded['platform'] ?? 'unknown'}'.trim();
      final peer = _upsertPeer(
        id: id,
        name: name.isEmpty ? host : name,
        platform: platform.isEmpty ? 'unknown' : platform,
        host: host,
        port: actualPort,
        online: true,
        persistAddress: true,
      );
      return peer;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<bool> _syncWithPeer(LanPeer peer) async {
    final client = HttpClient()..connectionTimeout = _httpTimeout;
    try {
      final body = await _exportJson();
      final req = await client
          .postUrl(Uri.parse('http://${peer.host}:${peer.port}/sync'))
          .timeout(_httpTimeout);
      req.headers.contentType = ContentType.json;
      req.headers.set('x-streak-auth', _authToken());
      req.headers.set('x-streak-device', LocalStore.deviceId);
      req.headers.set('x-streak-name', Uri.encodeComponent(deviceName));
      req.headers.set('x-streak-platform', Platform.operatingSystem);
      req.headers.set('x-streak-port', '$_serverPort');
      req.add(utf8.encode(body));

      final res = await req.close().timeout(_httpTimeout);
      if (res.statusCode == HttpStatus.unauthorized) {
        _markPeerError(peer, 'Wrong sync code on ${peer.name}');
        return false;
      }
      if (res.statusCode != HttpStatus.ok) {
        _markPeerError(peer, 'Sync error (${res.statusCode})');
        return false;
      }

      final remoteId = res.headers.value('x-streak-device')?.trim() ?? '';
      final remoteName = _decodeHeader(res.headers.value('x-streak-name')?.trim());
      final remotePlatform = res.headers.value('x-streak-platform')?.trim();
      final responseText =
          await utf8.decoder.bind(res).join().timeout(_httpTimeout);

      await _absorbJson(
        responseText,
        peerHost: peer.host,
        peerPort: peer.port,
      );

      final resolvedId = remoteId.isNotEmpty ? remoteId : peer.id;
      if (resolvedId != LocalStore.deviceId) {
        _upsertPeer(
          id: resolvedId,
          name: (remoteName == null || remoteName.isEmpty)
              ? peer.name
              : remoteName,
          platform: (remotePlatform == null || remotePlatform.isEmpty)
              ? peer.platform
              : remotePlatform,
          host: peer.host,
          port: peer.port,
          online: true,
          synced: true,
          persistAddress: peer.saved,
        );
      }
      return true;
    } catch (e) {
      _markPeerError(peer, 'Offline or unreachable');
      debugPrint('Sync with ${peer.address} failed: $e');
      return false;
    } finally {
      client.close(force: true);
    }
  }

  static void _markPeerError(LanPeer peer, String message) {
    final current = _peers[peer.id] ?? peer;
    _peers[current.id] = current.copyWith(online: false, lastError: message);
    state.emit();
  }

  static LanPeer _upsertPeer({
    required String id,
    required String name,
    required String platform,
    required String host,
    required int port,
    bool online = false,
    bool synced = false,
    bool persistAddress = false,
  }) {
    final now = DateTime.now();
    final address = '$host:$port';
    final byAddress = _findByAddress(host, port);
    var saved = persistAddress || (byAddress?.saved ?? false);
    if (byAddress != null && byAddress.id != id) {
      _peers.remove(byAddress.id);
    }
    final existing = _peers[id];
    if (existing != null) {
      saved = saved || existing.saved;
      if (existing.address != address && saved) {
        _replaceSavedAddress(existing.address, address);
      }
    } else if (saved) {
      _addSavedAddress(address);
    }
    final updated = LanPeer(
      id: id,
      name: name,
      platform: platform,
      host: host,
      port: port,
      saved: saved,
      online: online,
      lastSeenAt: now,
      lastSyncedAt: synced ? now : existing?.lastSyncedAt,
      lastError: null,
    );
    _peers[id] = updated;
    state.emit();
    return updated;
  }

  static LanPeer? _findByAddress(String host, int port) {
    for (final peer in _peers.values) {
      if (peer.host == host && peer.port == port) return peer;
    }
    return null;
  }

  static void _loadSavedPeers() {
    for (final raw in _savedAddresses()) {
      final parsed = _parseAddress(raw);
      if (parsed == null) continue;
      final (host, port) = parsed;
      final existing = _findByAddress(host, port);
      if (existing != null) {
        _peers[existing.id] = existing.copyWith(saved: true);
        continue;
      }
      final key = '$host:$port';
      _peers[key] = LanPeer(
        id: key,
        name: key,
        platform: 'unknown',
        host: host,
        port: port,
        saved: true,
      );
    }
  }

  static List<String> _savedAddresses() {
    final raw = LocalStore.setting<List<dynamic>>(_peersKey, const []);
    return raw.whereType<String>().toList();
  }

  static void _addSavedAddress(String address) {
    final set = _savedAddresses().toSet()..add(address);
    unawaited(LocalStore.writeSetting(_peersKey, set.toList()));
  }

  static void _replaceSavedAddress(String oldAddress, String newAddress) {
    final set = _savedAddresses().toSet()
      ..remove(oldAddress)
      ..add(newAddress);
    unawaited(LocalStore.writeSetting(_peersKey, set.toList()));
  }

  static Future<String> _exportJson() async {
    final payload = BackupService.syncPayload();
    final habits = payload['habits'] as List?;
    final notes = payload['notes'] as List?;
    final todos = payload['todos'] as List?;
    final focus = payload['focus'] as List?;
    final deleted = payload['deleted'] as Map?;
    if ((habits?.isEmpty ?? true) &&
        (notes?.isEmpty ?? true) &&
        (todos?.isEmpty ?? true) &&
        (focus?.isEmpty ?? true) &&
        (deleted?.isEmpty ?? true)) {
      return jsonEncode({
        'app': 'streak',
        'device': LocalStore.deviceId,
        'empty': true,
      });
    }
    final dataDir = (await appDataDir()).path;
    final portable = _makePathsPortable(payload, dataDir);
    return Isolate.run(() => jsonEncode(portable));
  }

  static Future<int> _absorbJson(
    String raw, {
    required String peerHost,
    required int? peerPort,
  }) async {
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return 0;
    }
    if (decoded is! Map) return 0;
    if (decoded['empty'] == true) return 0;
    final root = Map<String, dynamic>.from(decoded);
    if (root['device'] == LocalStore.deviceId) return 0;

    final dataDir = (await appDataDir()).path;
    final restored = await _restorePortablePaths(
      root,
      dataDir,
      peerHost: peerHost,
      peerPort: peerPort,
    );
    final data = BackupService.parseMapForSync(
      Map<String, dynamic>.from(restored as Map),
    );
    if (data == null) return 0;

    final brought = await LocalStore.guardWrites(() => FolderSync.absorb(data));
    if (brought > 0) {
      await LocalStore.idle();
      await _reload();
    }
    return brought;
  }

  static Object? _makePathsPortable(Object? value, String dataDir) =>
      switch (value) {
        Map() => {
            for (final entry in value.entries)
              '${entry.key}': _makePathsPortable(entry.value, dataDir),
          },
        List() => [
            for (final item in value) _makePathsPortable(item, dataDir),
          ],
        String() => _toPortablePath(value, dataDir),
        _ => value,
      };

  static String _toPortablePath(String value, String dataDir) {
    final (path, rest) = _splitQuery(value);
    final normPath = path.replaceAll(r'\', '/');
    final normRoot = dataDir.replaceAll(r'\', '/').replaceAll(RegExp(r'/+$'), '');
    for (final folder in CoverStorage.folders) {
      final prefix = '$normRoot/$folder/';
      if (normPath.startsWith(prefix)) {
        final name = normPath.substring(prefix.length);
        if (name.isNotEmpty && !name.contains('/') && name != '..') {
          return '$_filesPrefix$folder/$name$rest';
        }
      }
    }
    return value;
  }

  static Future<Object?> _restorePortablePaths(
    Object? value,
    String dataDir, {
    required String peerHost,
    required int? peerPort,
  }) async {
    switch (value) {
      case Map():
        final out = <String, dynamic>{};
        for (final entry in value.entries) {
          out['${entry.key}'] = await _restorePortablePaths(
            entry.value,
            dataDir,
            peerHost: peerHost,
            peerPort: peerPort,
          );
        }
        return out;
      case List():
        final out = <Object?>[];
        for (final item in value) {
          out.add(
            await _restorePortablePaths(
              item,
              dataDir,
              peerHost: peerHost,
              peerPort: peerPort,
            ),
          );
        }
        return out;
      case String():
        return _fromPortablePath(
          value,
          dataDir,
          peerHost: peerHost,
          peerPort: peerPort,
        );
      default:
        return value;
    }
  }

  static Future<String> _fromPortablePath(
    String value,
    String dataDir, {
    required String peerHost,
    required int? peerPort,
  }) async {
    final (path, rest) = _splitQuery(value);
    final parts = _parseAssetPath(path);
    if (parts == null) return value;
    final (folder, fileName) = parts;
    final local = File('$dataDir/$folder/$fileName');
    if (!local.existsSync() &&
        peerHost.isNotEmpty &&
        peerPort != null &&
        peerPort > 0) {
      await _downloadAsset(
        peerHost,
        peerPort,
        '$_filesPrefix$folder/$fileName',
        local,
      );
    }
    return local.existsSync() ? '${local.path}$rest' : value;
  }

  static Future<void> _downloadAsset(
    String host,
    int port,
    String assetPath,
    File target,
  ) async {
    final client = HttpClient()..connectionTimeout = _httpTimeout;
    final part = File('${target.path}.part');
    try {
      final uri = Uri.http('$host:$port', '/asset', {'path': assetPath});
      final req = await client.getUrl(uri).timeout(_httpTimeout);
      req.headers.set('x-streak-auth', _authToken());
      final res = await req.close().timeout(_httpTimeout);
      if (res.statusCode != HttpStatus.ok) return;
      target.parent.createSync(recursive: true);
      final sink = part.openWrite();
      await res.pipe(sink);
      await part.rename(target.path);
    } catch (_) {
      if (part.existsSync()) {
        try {
          part.deleteSync();
        } catch (_) {}
      }
    } finally {
      client.close(force: true);
    }
  }

  static Future<File?> _resolveLocalAsset(String assetPath) async {
    final parts = _parseAssetPath(assetPath);
    if (parts == null) return null;
    final (folder, fileName) = parts;
    final dir = await appDataDir();
    return File('${dir.path}/$folder/$fileName');
  }

  static (String, String)? _parseAssetPath(String path) {
    if (!path.startsWith(_filesPrefix)) return null;
    final rest = path.substring(_filesPrefix.length);
    final segments = rest.split('/');
    if (segments.length != 2) return null;
    final folder = segments[0];
    final file = segments[1];
    if (!CoverStorage.folders.contains(folder)) return null;
    if (file.isEmpty || file == '.' || file == '..' || file.contains('\\')) {
      return null;
    }
    return (folder, file);
  }

  static (String, String) _splitQuery(String value) {
    final cut = value.indexOf(RegExp(r'[?|]'));
    return cut < 0
        ? (value, '')
        : (value.substring(0, cut), value.substring(cut));
  }

  static Future<T> _enqueue<T>(Future<T> Function() task) {
    final completer = Completer<T>();
    _serial = _serial.then((_) async {
      try {
        completer.complete(await task());
      } catch (e, s) {
        completer.completeError(e, s);
      }
    });
    return completer.future;
  }

  static (String, int)? _parseAddress(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final clean = trimmed
        .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
        .split('/')
        .first;
    final colon = clean.lastIndexOf(':');
    if (colon > 0) {
      final host = clean.substring(0, colon).trim();
      final port = int.tryParse(clean.substring(colon + 1).trim());
      if (host.isEmpty || port == null || port <= 0 || port > 65535) {
        return null;
      }
      return (host, port);
    }
    return (clean, defaultPort);
  }

  static bool _isPrivateLanIp(String ip) {
    if (ip.startsWith('192.168.') || ip.startsWith('10.')) return true;
    if (ip.startsWith('172.')) {
      final second = int.tryParse(ip.split('.')[1]);
      return second != null && second >= 16 && second <= 31;
    }
    return false;
  }

  static String _authToken([String? key]) =>
      sha256.convert(utf8.encode('streak-lan-auth:${key ?? syncKey}')).toString();

  static String _groupTag([String? key]) => sha256
      .convert(utf8.encode('streak-lan-group:${key ?? syncKey}'))
      .toString()
      .substring(0, 16);

  static bool _sameToken(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static String? _decodeHeader(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return Uri.decodeComponent(raw);
    } catch (_) {
      return raw;
    }
  }

  static String _generateKey() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    String chunk() =>
        List.generate(4, (_) => alphabet[random.nextInt(alphabet.length)])
            .join();
    return '${chunk()}-${chunk()}';
  }

  @visibleForTesting
  static void resetForTest() {
    _peers.clear();
    _lastSyncedAt = null;
    _lastError = null;
  }
}
