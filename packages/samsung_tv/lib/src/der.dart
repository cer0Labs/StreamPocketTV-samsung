import 'dart:convert';
import 'dart:typed_data';

/// Escribe y lee DER, el formato de las claves y los certificados. Solo lo que hace falta aquí.
abstract final class Der {
  static const integerTag = 0x02;
  static const octetStringTag = 0x04;
  static const oidTag = 0x06;
  static const utf8Tag = 0x0c;
  static const printableTag = 0x13;
  static const ia5Tag = 0x16;
  static const utcTimeTag = 0x17;
  static const generalizedTimeTag = 0x18;
  static const sequenceTag = 0x30;
  static const setTag = 0x31;

  /// Un valor con su etiqueta y su longitud delante.
  static Uint8List value(int tag, List<int> content) {
    final length = content.length;
    final size = <int>[];
    if (length < 0x80) {
      size.add(length);
    } else {
      for (var rest = length; rest > 0; rest >>= 8) {
        size.insert(0, rest & 0xff);
      }
      size.insert(0, 0x80 | size.length);
    }
    return Uint8List.fromList([tag, ...size, ...content]);
  }

  static Uint8List sequence(List<List<int>> items) => value(sequenceTag, _join(items));

  static Uint8List set(List<List<int>> items) => value(setTag, _join(items));

  /// Un valor dentro de la etiqueta de contexto [number]: `[0] { … }`.
  static Uint8List context(int number, List<int> content) => value(0xa0 | number, content);

  static Uint8List integer(BigInt number) => value(integerTag, bytesOf(number));

  static Uint8List nothing() => value(0x05, const []);

  static Uint8List octetString(List<int> content) => value(octetStringTag, content);

  static Uint8List bitString(List<int> content) => value(0x03, [0, ...content]);

  static Uint8List utf8String(String text) => value(utf8Tag, utf8.encode(text));

  static Uint8List printableString(String text) => value(printableTag, ascii.encode(text));

  static Uint8List ia5String(String text) => value(ia5Tag, ascii.encode(text));

  /// Un instante, sin fracciones de segundo, como lo pide X.509: hasta 2049 con el año en dos cifras.
  static Uint8List time(DateTime moment) {
    final utc = moment.toUtc();
    String two(int number) => number.toString().padLeft(2, '0');
    final rest = '${two(utc.month)}${two(utc.day)}${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
    return utc.year < 2050
        ? value(utcTimeTag, ascii.encode('${two(utc.year % 100)}$rest'))
        : value(generalizedTimeTag, ascii.encode('${utc.year.toString().padLeft(4, '0')}$rest'));
  }

  static Uint8List oid(String dotted) {
    final parts = dotted.split('.').map(int.parse).toList();
    final content = <int>[parts[0] * 40 + parts[1]];
    for (final part in parts.skip(2)) {
      final groups = <int>[part & 0x7f];
      for (var rest = part >> 7; rest > 0; rest >>= 7) {
        groups.insert(0, 0x80 | (rest & 0x7f));
      }
      content.addAll(groups);
    }
    return value(oidTag, content);
  }

  /// Los bytes de [number], que no es negativo, con el cero delante que lo deja claro.
  static Uint8List bytesOf(BigInt number) {
    if (number == BigInt.zero) return Uint8List(1);
    final bytes = <int>[];
    for (var rest = number; rest > BigInt.zero; rest >>= 8) {
      bytes.add((rest & BigInt.from(0xff)).toInt());
    }
    if (bytes.last & 0x80 != 0) bytes.add(0);
    return Uint8List.fromList(bytes.reversed.toList());
  }

  static List<int> _join(List<List<int>> items) => [for (final item in items) ...item];
}

/// Un valor DER leído.
class DerNode {
  DerNode._(this.tag, this.encoded, this.content);

  /// Lee el primer valor de [bytes].
  factory DerNode.parse(Uint8List bytes) => _read(bytes, 0).node;

  final int tag;

  /// El valor entero, con su etiqueta y su longitud.
  final Uint8List encoded;
  final Uint8List content;

  /// Los valores que contiene, si es una lista o un conjunto.
  late final List<DerNode> children = () {
    final found = <DerNode>[];
    for (var at = 0; at < content.length;) {
      final (:node, :end) = _read(content, at);
      found.add(node);
      at = end;
    }
    return found;
  }();

  BigInt get asInteger => content.fold(BigInt.zero, (number, byte) => (number << 8) | BigInt.from(byte));

  String get asText => utf8.decode(content, allowMalformed: true);

  DateTime get asTime {
    final text = ascii.decode(content);
    final hasShortYear = tag == Der.utcTimeTag;
    final year = hasShortYear ? int.parse(text.substring(0, 2)) : int.parse(text.substring(0, 4));
    final rest = text.substring(hasShortYear ? 2 : 4);
    int two(int at) => int.parse(rest.substring(at, at + 2));
    // En dos cifras, de 50 a 99 es el siglo pasado.
    final fullYear = hasShortYear ? (year < 50 ? 2000 + year : 1900 + year) : year;
    return DateTime.utc(fullYear, two(0), two(2), two(4), two(6), rest.length >= 11 ? two(8) : 0);
  }

  /// Si es el identificador [dotted].
  bool isOid(String dotted) => tag == Der.oidTag && sameBytes(encoded, Der.oid(dotted));

  static ({DerNode node, int end}) _read(Uint8List bytes, int start) {
    const broken = FormatException('DER incompleto');
    if (start + 2 > bytes.length) throw broken;
    final tag = bytes[start];
    var at = start + 1;
    var length = bytes[at++];
    if (length >= 0x80) {
      final count = length & 0x7f;
      if (count == 0 || count > 4 || at + count > bytes.length) throw broken;
      length = 0;
      for (var i = 0; i < count; i++) {
        length = (length << 8) | bytes[at++];
      }
    }
    final end = at + length;
    if (end > bytes.length) throw broken;
    return (node: DerNode._(tag, Uint8List.sublistView(bytes, start, end), Uint8List.sublistView(bytes, at, end)), end: end);
  }
}

/// Si [a] y [b] son iguales byte a byte.
bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// El primer bloque PEM de la clase [label] que haya en [text], o nulo.
Uint8List? decodePem(String text, String label) {
  final match = RegExp('-----BEGIN $label-----([A-Za-z0-9+/=\\s]+)-----END $label-----').firstMatch(text);
  return match == null ? null : base64.decode(match.group(1)!.replaceAll(RegExp(r'\s'), ''));
}

/// [bytes] como un bloque PEM de la clase [label].
String encodePem(List<int> bytes, String label) => '-----BEGIN $label-----\n${wrapBase64(bytes, 64)}\n-----END $label-----\n';

/// [bytes] en base64, partido en líneas de [width] letras.
String wrapBase64(List<int> bytes, int width) {
  final text = base64.encode(bytes);
  return [
    for (var at = 0; at < text.length; at += width) text.substring(at, at + width > text.length ? text.length : at + width),
  ].join('\n');
}
