import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/remote/fluxer_live.dart';

void main() {
  testWidgets('manda una imagen JPEG pequeña y no repite si no cambia nada', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: const ColoredBox(color: Colors.teal, child: SizedBox.expand()),
    ));
    final sent = <Uint8List>[];
    await tester.runAsync(() async {
      FluxerLive.instance.start(ttl: 10, captureKey: key, send: (jpeg) async {
        sent.add(jpeg);
        return true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      FluxerLive.instance.stop();
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    });
    expect(sent, hasLength(1));
    expect(sent.first.sublist(0, 2), [0xFF, 0xD8]);
  });
}
