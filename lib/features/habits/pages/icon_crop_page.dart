import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/utils/cover_storage.dart';

const _exported = 320;
const _maxZoom = 6.0;

Future<String?> pickIconPhoto(BuildContext context) async {
  final source = await CoverStorage.pick();
  if (source == null) return null;
  if (!context.mounted) {
    await CoverStorage.forget(source);
    return null;
  }
  final cut = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => IconCropPage(path: source),
    ),
  );
  await CoverStorage.forget(source);
  return cut;
}

Rect iconCropSource(Size picture, Offset center, double zoom) {
  final side = picture.shortestSide / zoom;
  final x = center.dx.clamp(side / 2, picture.width - side / 2);
  final y = center.dy.clamp(side / 2, picture.height - side / 2);
  return Rect.fromCenter(center: Offset(x, y), width: side, height: side);
}

class IconCropPage extends StatefulWidget {
  const IconCropPage({super.key, required this.path});

  final String path;

  @override
  State<IconCropPage> createState() => _IconCropPageState();
}

class _IconCropPageState extends State<IconCropPage> {
  ui.Image? _image;
  bool _failed = false;
  bool _saving = false;
  double _zoom = 1;
  double _zoomFrom = 1;
  Offset _center = Offset.zero;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final buffer = await ui.ImmutableBuffer.fromFilePath(widget.path);
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (width, height) {
          final shrink = 1600 / math.max(width, height);
          return shrink >= 1
              ? const ui.TargetImageSize()
              : ui.TargetImageSize(
                  width: math.max(1, (width * shrink).round()),
                  height: math.max(1, (height * shrink).round()),
                );
        },
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _image = frame.image;
        _center = Offset(frame.image.width / 2, frame.image.height / 2);
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Size get _picture =>
      Size(_image!.width.toDouble(), _image!.height.toDouble());

  Rect get _source => iconCropSource(_picture, _center, _zoom);

  void _setZoom(double zoom) => setState(() {
        _zoom = zoom.clamp(1.0, _maxZoom);
        _center = _source.center;
      });

  void _move(ScaleUpdateDetails details, double side) {
    final scale = _source.width / side;
    setState(() {
      _zoom = (_zoomFrom * details.scale).clamp(1.0, _maxZoom);
      _center -= details.focalPointDelta * scale;
      _center = _source.center;
    });
  }

  Future<void> _save() async {
    if (_saving || _image == null) return;
    setState(() => _saving = true);
    String? saved;
    try {
      final recorder = ui.PictureRecorder();
      final side = _exported.toDouble();
      _CropPainter(_image!, _source)
          .paint(Canvas(recorder), Size.square(side));
      final picture = recorder.endRecording();
      final image = await picture.toImage(_exported, _exported);
      picture.dispose();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dot = widget.path.lastIndexOf('.');
      final dest = '${widget.path.substring(0, dot)}_icon.png';
      await File(dest).writeAsBytes(data!.buffer.asUint8List());
      saved = dest;
    } catch (_) {
      saved = null;
    }
    if (!mounted) return;
    if (saved == null) {
      setState(() {
        _saving = false;
        _failed = true;
      });
      return;
    }
    Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        leading: IconButton(
          tooltip: context.l10n.cancel,
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          context.l10n.icon_photo,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: _failed
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.imageOff, size: 36, color: context.tokens.muted),
                    const SizedBox(height: 12),
                    Text(
                      context.l10n.icon_photo_error,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.tokens.muted),
                    ),
                  ],
                ),
              )
            : image == null
                ? const Center(child: CircularProgressIndicator())
                : _editor(context, image),
      ),
    );
  }

  Widget _editor(BuildContext context, ui.Image image) {
    final source = _source;
    return LayoutBuilder(
      builder: (context, box) {
        final side = math
            .min(box.maxWidth - 40, box.maxHeight - 250)
            .clamp(140.0, 420.0);
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Center(
              child: SizedBox(
                width: side,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Listener(
                      onPointerSignal: (event) {
                        if (event is PointerScrollEvent) {
                          _setZoom(_zoom * (event.scrollDelta.dy > 0 ? 0.92 : 1.08));
                        }
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onScaleStart: (_) => _zoomFrom = _zoom,
                        onScaleUpdate: (details) => _move(details, side),
                        child: _Cut(image: image, source: source, side: side),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(LucideIcons.zoomOut, size: 18, color: context.tokens.muted),
                        Expanded(
                          child: Slider(
                            value: _zoom,
                            min: 1,
                            max: _maxZoom,
                            onChanged: _setZoom,
                          ),
                        ),
                        Icon(LucideIcons.zoomIn, size: 18, color: context.tokens.muted),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final size in const [58.0, 40.0, 24.0]) ...[
                          _Cut(image: image, source: source, side: size),
                          if (size > 24) const SizedBox(width: 18),
                        ],
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        onPressed: _saving ? null : _save,
                        child: Text(context.l10n.icon_photo_use),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Cut extends StatelessWidget {
  const _Cut({required this.image, required this.source, required this.side});

  final ui.Image image;
  final Rect source;
  final double side;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(side * 0.28),
      child: ColoredBox(
        color: context.colors.surfaceContainerHighest,
        child: CustomPaint(
          size: Size.square(side),
          painter: _CropPainter(image, source),
        ),
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  const _CropPainter(this.image, this.source);

  final ui.Image image;
  final Rect source;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
        image,
        source,
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      );

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.image != image || old.source != source;
}
