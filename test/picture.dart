import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Carga las letras de la app y las del sistema: sin esto, los tests escriben cuadrados.
Future<void> loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<Object?>;
  for (final family in manifest.cast<Map<String, Object?>>()) {
    final loader = FontLoader(family['family']! as String);
    for (final font in (family['fonts']! as List<Object?>).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
  }
  // Los nombres van con mayúsculas o sin ellas según el sistema, y Linux los distingue.
  final system = Directory('${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts');
  final files = {for (final file in system.listSync().whereType<File>()) file.uri.pathSegments.last.toLowerCase(): file};
  final roboto = FontLoader('Roboto');
  for (final name in ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']) {
    final file = files[name] ?? (throw StateError('Falta la letra $name en ${system.path}'));
    roboto.addFont(file.readAsBytes().then(ByteData.sublistView));
  }
  await roboto.load();
}

/// Lo que se ve, con sus sombras: en los tests, Flutter las cambia por rayas.
Future<ui.Image> takePicture(WidgetTester tester, {double ratio = 1}) async {
  debugDisableShadows = false;
  void repaint(Element element) {
    element.renderObject?.markNeedsPaint();
    element.visitChildren(repaint);
  }

  tester.binding.rootElement!.visitChildren(repaint);
  await tester.pump();
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  final view = tester.view;
  final image = await tester.runAsync(() => layer.toImage(Offset.zero & view.physicalSize, pixelRatio: ratio / view.devicePixelRatio));
  debugDisableShadows = true;
  return image!;
}

/// Guarda en [path] lo que se ve.
Future<void> savePicture(WidgetTester tester, String path, {double ratio = 2}) async {
  final image = await takePicture(tester, ratio: ratio);
  await tester.runAsync(() async {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// Pone la pantalla del móvil a [size].
void setPhone(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
}
