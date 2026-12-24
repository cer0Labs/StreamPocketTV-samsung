import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Un fichero de un paquete. El nombre lleva barras normales.
typedef PackageFile = ({String name, Uint8List content});

const _localHeader = 0x04034b50;
const _directoryHeader = 0x02014b50;
const _directoryEnd = 0x06054b50;
const _utf8Names = 0x0800;
const _stored = 0;
const _deflated = 8;

/// Los ficheros de un ZIP, que es lo que es un paquete de Samsung, en su orden. Las carpetas no cuentan.
List<PackageFile> unzip(Uint8List bytes) {
  const broken = FormatException('El paquete no es un ZIP completo');
  final data = ByteData.sublistView(bytes);
  // El índice está al final, detrás de un comentario que casi nunca hay.
  var end = bytes.length - 22;
  while (end >= 0 && data.getUint32(end, Endian.little) != _directoryEnd) {
    end--;
  }
  if (end < 0) throw broken;
  final count = data.getUint16(end + 10, Endian.little);
  var at = data.getUint32(end + 16, Endian.little);
  final files = <PackageFile>[];
  try {
    for (var i = 0; i < count; i++) {
      if (data.getUint32(at, Endian.little) != _directoryHeader) throw broken;
      final method = data.getUint16(at + 10, Endian.little);
      final checksum = data.getUint32(at + 16, Endian.little);
      final packedSize = data.getUint32(at + 20, Endian.little);
      final nameLength = data.getUint16(at + 28, Endian.little);
      final skipped = data.getUint16(at + 30, Endian.little) + data.getUint16(at + 32, Endian.little);
      final local = data.getUint32(at + 42, Endian.little);
      final name = utf8.decode(Uint8List.sublistView(bytes, at + 46, at + 46 + nameLength));
      at += 46 + nameLength + skipped;
      if (name.endsWith('/')) continue;

      final start = local + 30 + data.getUint16(local + 26, Endian.little) + data.getUint16(local + 28, Endian.little);
      final packed = Uint8List.sublistView(bytes, start, start + packedSize);
      final content = switch (method) {
        _stored => packed,
        _deflated => Uint8List.fromList(ZLibDecoder(raw: true).convert(packed)),
        _ => throw FormatException('Compresión desconocida en el paquete: $method'),
      };
      if (crc32(content) != checksum) throw broken;
      files.add((name: name, content: content));
    }
  } on RangeError {
    throw broken;
  }
  return files;
}

/// Un ZIP con [files], en su orden.
Uint8List zip(List<PackageFile> files) {
  final body = BytesBuilder(copy: false);
  final directory = BytesBuilder(copy: false);
  for (final (:name, :content) in files) {
    final path = utf8.encode(name);
    final packed = ZLibEncoder(raw: true, level: 9).convert(content);
    final offset = body.length;
    // Va delante de cada fichero y, repetido, en el índice.
    final common = ByteData(26)
      ..setUint16(0, 20, Endian.little)
      ..setUint16(2, _utf8Names, Endian.little)
      ..setUint16(4, _deflated, Endian.little)
      // El 1 de enero de 1980, el primer día que admite un ZIP.
      ..setUint16(8, 0x0021, Endian.little)
      ..setUint32(10, crc32(content), Endian.little)
      ..setUint32(14, packed.length, Endian.little)
      ..setUint32(18, content.length, Endian.little)
      ..setUint16(22, path.length, Endian.little);
    final place = ByteData(14)..setUint32(10, offset, Endian.little);
    body
      ..add(_uint32(_localHeader))
      ..add(common.buffer.asUint8List())
      ..add(path)
      ..add(packed);
    directory
      ..add(_uint32(_directoryHeader))
      ..add([20, 0])
      ..add(common.buffer.asUint8List())
      ..add(place.buffer.asUint8List())
      ..add(path);
  }
  final end = ByteData(22)
    ..setUint32(0, _directoryEnd, Endian.little)
    ..setUint16(8, files.length, Endian.little)
    ..setUint16(10, files.length, Endian.little)
    ..setUint32(12, directory.length, Endian.little)
    ..setUint32(16, body.length, Endian.little);
  return (body
        ..add(directory.takeBytes())
        ..add(end.buffer.asUint8List()))
      .takeBytes();
}

Uint8List _uint32(int number) => (ByteData(4)..setUint32(0, number, Endian.little)).buffer.asUint8List();

final _crcTable = List<int>.generate(256, (index) {
  var value = index;
  for (var bit = 0; bit < 8; bit++) {
    value = value.isOdd ? 0xedb88320 ^ (value >> 1) : value >> 1;
  }
  return value;
});

/// La suma de comprobación que usan los ZIP.
int crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xff] ^ (crc >> 8);
  }
  return crc ^ 0xffffffff;
}
