import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/core/widgets/cover_mover.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  testWidgets('the picture follows the finger, even with several moves per frame', (tester) async {
    final file = File('${Directory.systemTemp.createTempSync('cover').path}/tall.png');
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 100, 400), Paint());
      final image = await recorder.endRecording().toImage(100, 400);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      file.writeAsBytesSync(bytes!.buffer.asUint8List());
      final loaded = Completer<void>();
      FileImage(file)
          .resolve(ImageConfiguration.empty)
          .addListener(ImageStreamListener((_, _) => loaded.complete()));
      await loaded.future;
    });
    var spot = Alignment.center;
    await pumpScreen(
      tester,
      Center(
        child: SizedBox(
          width: 100,
          height: 100,
          child: StatefulBuilder(
            builder: (context, setState) => CoverMover(
              path: file.path,
              spot: spot,
              onMoved: (value) => setState(() => spot = value),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(LucideIcons.moveVertical), findsOneWidget);

    final finger = await tester.startGesture(tester.getCenter(find.byType(CoverMover)));
    await finger.moveBy(const Offset(0, 20));
    await tester.pump();
    final from = spot.y;
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(const Offset(0, 10));
    }
    await tester.pump();
    expect(spot.y - from, closeTo(-60 * 2 / 300, 0.001));
    await finger.up();
    file.parent.deleteSync(recursive: true);
  });
}
