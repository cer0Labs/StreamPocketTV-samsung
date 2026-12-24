// Dibuja todas las pantallas en hojas, para revisarlas de un vistazo:
//     flutter test tool/screens_test.dart --dart-define=OUT=carpeta [--dart-define=LANG=es] [--dart-define=SIZE=412x915]
//         [--dart-define=SCALE=1.0] [--dart-define=ONLY=allow,compare.2] [--dart-define=NAMES=false]
// La de la portada, docs/pantallas.png, es ONLY=allow,compare.2,turnOff,done NAMES=false.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/copy.dart';
import 'package:streampockettv_installer/src/guide_page.dart';
import 'package:streampockettv_installer/src/theme.dart';
import 'package:streampockettv_installer/src/voice.dart';

import '../test/picture.dart';
import '../test/still_guide.dart';

const _out = String.fromEnvironment('OUT', defaultValue: 'build/pantallas');
const _language = String.fromEnvironment('LANG', defaultValue: 'es');
const _size = String.fromEnvironment('SIZE', defaultValue: '412x915');
const _scale = String.fromEnvironment('SCALE', defaultValue: '1.0');
const _only = String.fromEnvironment('ONLY');
const _names = bool.fromEnvironment('NAMES', defaultValue: true);
const _columns = 6;
const _rows = 3;

void main() {
  setUpAll(loadFonts);

  testWidgets('pantallas en $_language, $_size, letra $_scale', (tester) async {
    final [width, height] = _size.split('x').map(double.parse).toList();
    setPhone(tester, Size(width, height));
    tester.platformDispatcher
      ..textScaleFactorTestValue = double.parse(_scale)
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    final wanted = _only.split(',').where((name) => name.isNotEmpty).toSet();
    final (copy, guides) = (await tester.runAsync(() async => (await Copy.load(_language), await StillGuide.all())))!;
    final pictures = <(String, ui.Image)>[];
    for (final (name, guide) in guides) {
      if (wanted.isNotEmpty && !wanted.contains(name) && !wanted.contains(name.split('.').first)) continue;
      final voice = Voice(guide.phone);
      await voice.prepare(copy.voice);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: appTheme(),
          home: GuidePage(guide: guide, copy: copy, voice: voice),
        ),
      );
      await tester.runAsync(() => precacheImage(const AssetImage('assets/images/logo.png'), tester.element(find.byType(GuidePage))));
      await tester.pump(const Duration(milliseconds: 400));
      final error = tester.takeException();
      if (error != null) debugPrint('*** $name: ${'$error'.split('\n').first}');
      pictures.add((name, await takePicture(tester)));
    }
    for (var sheet = 0; sheet * _columns * _rows < pictures.length; sheet++) {
      await _saveSheet(
        tester,
        pictures.skip(sheet * _columns * _rows).take(_columns * _rows).toList(),
        '$_out/${_language}_${_size}_${_scale}_${sheet + 1}.png',
      );
    }
  });
}

/// Pone [pictures] en una hoja, cada una con su nombre.
Future<void> _saveSheet(WidgetTester tester, List<(String, ui.Image)> pictures, String path) async {
  const gap = 14.0;
  const caption = _names ? 30.0 : 0.0;
  final (width, height) = (pictures.first.$2.width.toDouble(), pictures.first.$2.height.toDouble());
  final columns = min(_columns, pictures.length);
  final rows = (pictures.length / columns).ceil();
  final size = Size(columns * (width + gap) + gap, rows * (height + caption + gap) + gap);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(const Color(0xFF9AA0B5), BlendMode.src);
  for (final (index, (name, picture)) in pictures.indexed) {
    final place = Offset(gap + index % columns * (width + gap), gap + index ~/ columns * (height + caption + gap));
    final label = TextPainter(
      text: TextSpan(
        text: name,
        style: const TextStyle(fontFamily: 'Roboto', fontSize: 22, color: Colors.black, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (_names) label.paint(canvas, place);
    canvas.drawImage(picture, place + const Offset(0, caption), Paint()..filterQuality = FilterQuality.high);
  }
  await tester.runAsync(() async {
    final image = await recorder.endRecording().toImage(size.width.ceil(), size.height.ceil());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}
