import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/cover_image.dart';

class CoverMover extends StatefulWidget {
  const CoverMover({
    super.key,
    required this.path,
    required this.spot,
    this.onMoved,
    this.clarity = 100,
    this.dim = 0,
  });

  final String path;
  final Alignment spot;
  final ValueChanged<Alignment>? onMoved;
  final int clarity;
  final double dim;

  @override
  State<CoverMover> createState() => _CoverMoverState();
}

class _CoverMoverState extends State<CoverMover> {
  late final _listener = ImageStreamListener(
    (info, _) {
      final size = Size(info.image.width.toDouble(), info.image.height.toDouble());
      info.dispose();
      if (mounted && size != _picture) setState(() => _picture = size);
    },
    onError: (_, _) {},
  );
  ImageStream? _stream;
  Size? _picture;
  bool _held = false;
  late Alignment _spot = widget.spot;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measure();
  }

  @override
  void didUpdateWidget(CoverMover old) {
    super.didUpdateWidget(old);
    if (old.path == widget.path) return;
    _picture = null;
    _measure();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  void _measure() {
    final next = FileImage(File(widget.path))
        .resolve(createLocalImageConfiguration(context));
    if (next.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = next..addListener(_listener);
  }

  Offset _spare(Size frame) {
    final picture = _picture;
    if (picture == null || picture.isEmpty) return Offset.zero;
    final scale = math.max(
      frame.width / picture.width,
      frame.height / picture.height,
    );
    return Offset(
      picture.width * scale - frame.width,
      picture.height * scale - frame.height,
    );
  }

  void _drag(Offset delta, Offset spare) {
    double moved(double at, double by, double room) =>
        room < 1 ? at : (at - by * 2 / room).clamp(-1.0, 1.0);
    _spot = Alignment(
      moved(_spot.x, delta.dx, spare.dx),
      moved(_spot.y, delta.dy, spare.dy),
    );
    widget.onMoved!(_spot);
  }

  void _hold(bool held) => setState(() {
        if (held) _spot = widget.spot;
        _held = held;
      });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final spare = _spare(box.biggest);
        final tall = widget.onMoved != null && spare.dy >= 1;
        final wide = widget.onMoved != null && spare.dx >= 1;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: tall ? (_) => _hold(true) : null,
          onVerticalDragUpdate: tall ? (drag) => _drag(drag.delta, spare) : null,
          onVerticalDragEnd: tall ? (_) => _hold(false) : null,
          onVerticalDragCancel: tall ? () => _hold(false) : null,
          onHorizontalDragStart: wide ? (_) => _hold(true) : null,
          onHorizontalDragUpdate: wide ? (drag) => _drag(drag.delta, spare) : null,
          onHorizontalDragEnd: wide ? (_) => _hold(false) : null,
          onHorizontalDragCancel: wide ? () => _hold(false) : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CoverImage(
                path: widget.path,
                clarity: widget.clarity,
                spot: widget.spot,
              ),
              AnimatedOpacity(
                opacity: _held ? 0 : 1,
                duration: const Duration(milliseconds: 180),
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: widget.dim),
                ),
              ),
              if (tall || wide)
                PositionedDirectional(
                  start: 8,
                  bottom: 8,
                  end: 8,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _held ? 0 : 1,
                      duration: const Duration(milliseconds: 180),
                      child: Align(
                        alignment: AlignmentDirectional.bottomStart,
                        child: _Hint(sideways: wide && !tall),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.sideways});

  final bool sideways;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 5, 11, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              sideways ? LucideIcons.moveHorizontal : LucideIcons.moveVertical,
              size: 14,
              color: Colors.white,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                context.l10n.cover_move_hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
