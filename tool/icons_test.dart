// Dibuja el icono de la app en todos los tamaños que piden Android y iPhone, y los deja en su sitio:
//     flutter test tool/icons_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show instantiateImageCodec;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samsung_tv/src/zip.dart';
import 'package:streampockettv_installer/src/theme.dart';

import '../test/picture.dart';

const _android = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';

void main() {
  testWidgets('iconos', (tester) async {
    Future<void> draw(String path, int size, Widget icon) async {
      setPhone(tester, Size.square(size.toDouble()));
      await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: icon));
      await tester.runAsync(() => precacheImage(const AssetImage('assets/images/logo.png'), tester.element(find.byWidget(icon))));
      await tester.pump();
      await savePicture(tester, path, ratio: 1);
    }

    for (final (density, scale) in [('mdpi', 1.0), ('hdpi', 1.5), ('xhdpi', 2.0), ('xxhdpi', 3.0), ('xxxhdpi', 4.0)]) {
      await draw('$_android/mipmap-$density/ic_launcher.png', (48 * scale).round(), const _Icon(shape: _Shape.rounded));
      // Desde Android 8, el fondo y el dibujo van aparte, y el móvil recorta el conjunto como quiere.
      await draw('$_android/mipmap-$density/ic_launcher_foreground.png', (108 * scale).round(), const _Icon(shape: _Shape.foreground));
    }
    for (final file in Directory(_ios).listSync().whereType<File>().where((file) => file.path.endsWith('.png'))) {
      final [_, points, factor] = RegExp(r'Icon-App-([\d.]+)x[\d.]+@(\d)x').firstMatch(file.path)!.groups([0, 1, 2]);
      await draw(file.path, (double.parse(points!) * int.parse(factor!)).round(), const _Icon(shape: _Shape.square));
      await tester.runAsync(() async => file.writeAsBytesSync(await _opaque(file.readAsBytesSync())));
    }
    // El de la portada del repositorio y el de Google Play.
    await draw('docs/icono.png', 512, const _Icon(shape: _Shape.square));
  });
}

/// El mismo PNG sin canal de transparencia: la tienda de Apple no admite iconos que lo lleven, aunque no se use.
Future<Uint8List> _opaque(Uint8List png) async {
  final image = (await (await instantiateImageCodec(png)).getNextFrame()).image;
  final pixels = (await image.toByteData())!.buffer.asUint8List();
  final lines = BytesBuilder();
  for (var y = 0; y < image.height; y++) {
    lines.addByte(0);
    for (var at = y * image.width * 4; at < (y + 1) * image.width * 4; at += 4) {
      lines.add(Uint8List.sublistView(pixels, at, at + 3));
    }
  }
  Uint8List number(int value) => (ByteData(4)..setUint32(0, value)).buffer.asUint8List();
  Uint8List part(String kind, List<int> content) {
    final body = Uint8List.fromList([...ascii.encode(kind), ...content]);
    return Uint8List.fromList([...number(content.length), ...body, ...number(crc32(body))]);
  }

  return Uint8List.fromList([
    ...png.take(8),
    // Ocho bits por color, y solo rojo, verde y azul.
    ...part('IHDR', [...number(image.width), ...number(image.height), 8, 2, 0, 0, 0]),
    ...part('IDAT', zlib.encode(lines.takeBytes())),
    ...part('IEND', const []),
  ]);
}

enum _Shape { rounded, square, foreground }

/// Una tele con el logotipo dentro, sobre los colores de la marca.
class _Icon extends StatelessWidget {
  const _Icon({required this.shape});

  final _Shape shape;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      final size = space.maxWidth;
      // En el de Android 8, lo que se ve seguro es el círculo del centro, de 66 de 108.
      final width = size * (shape == _Shape.foreground ? 0.56 : 0.8);
      final tv = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: width,
            height: width * 0.68,
            decoration: BoxDecoration(color: Palette.navy, borderRadius: BorderRadius.circular(width * 0.12)),
            child: Image.asset(
              'assets/images/logo.png',
              fit: BoxFit.cover,
              alignment: const Alignment(0, 0.25),
              filterQuality: FilterQuality.high,
            ),
          ),
          Container(width: width * 0.16, height: width * 0.06, color: Palette.navy),
          Container(
            width: width * 0.44,
            height: width * 0.055,
            decoration: BoxDecoration(color: Palette.navy, borderRadius: BorderRadius.circular(width)),
          ),
        ],
      );
      if (shape == _Shape.foreground) return Center(child: tv);
      return Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: Palette.brand,
          borderRadius: shape == _Shape.rounded ? BorderRadius.circular(size * 0.22) : null,
        ),
        child: tv,
      );
    },
  );
}
