import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'signature.dart';
import 'zip.dart';

/// El paquete de una app de tele (`.wgt`), y lo que dice de sí mismo.
class TvPackage {
  TvPackage._(this.bytes, {required this.appId, required this.version, required this.requiredTizen, required this.isSigned});

  /// Lee el paquete. Falla si no lo es.
  factory TvPackage.read(Uint8List bytes) {
    final files = {for (final file in unzip(bytes)) file.name: file.content};
    final config = utf8.decode(files['config.xml'] ?? (throw const FormatException('El paquete no lleva config.xml')));
    final application = RegExp(r'<tizen:application\s[^>]*>').firstMatch(config)?.group(0) ?? '';
    final widget = RegExp(r'<widget\s[^>]*>').firstMatch(config)?.group(0) ?? '';
    String attribute(String element, String name) =>
        RegExp('\\s$name="([^"]*)"').firstMatch(element)?.group(1) ?? (throw FormatException('A config.xml le falta $name'));
    return TvPackage._(
      bytes,
      appId: attribute(application, 'id'),
      version: attribute(widget, 'version'),
      requiredTizen: attribute(application, 'required_version'),
      isSigned: files.containsKey('author-signature.xml') && files.containsKey('signature1.xml'),
    );
  }

  /// La misma app con otro identificador de paquete: para una tele que tenga reservado el suyo. Son diez letras o números. Si
  /// estaba firmada, deja de estarlo.
  TvPackage withPackage(String id) {
    if (!RegExp(r'^[A-Za-z0-9]{10}$').hasMatch(id)) throw ArgumentError.value(id, 'id');
    final own = appId.split('.').first;
    final files = [
      for (final file in unzip(bytes).where((file) => !isSignature(file.name)))
        if (file.name == 'config.xml')
          (
            name: file.name,
            content: Uint8List.fromList(
              utf8.encode(utf8.decode(file.content).replaceAll('id="$own.', 'id="$id.').replaceAll('package="$own"', 'package="$id"')),
            ),
          )
        else
          file,
    ];
    return TvPackage.read(zip(files));
  }

  final Uint8List bytes;

  /// `Paquete.Nombre`, como la conoce la tele.
  final String appId;
  final String version;

  /// La versión de Tizen que necesita, como mínimo.
  final String requiredTizen;

  /// Si viene ya firmado por quien hizo la app. Así lo admiten las teles anteriores a Tizen 7, sin ninguna cuenta.
  final bool isSigned;
}

/// La huella SHA-256 de [bytes], en hexadecimal.
String sha256Of(Uint8List bytes) => SHA256Digest().process(bytes).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

/// Compara dos versiones, número a número: `1.10` es mayor que `1.9`. Lo que no es un número cuenta como 0.
int compareVersions(String a, String b) {
  List<int> numbers(String version) => version.split('.').map((part) => int.tryParse(part.trim()) ?? 0).toList();
  final (left, right) = (numbers(a), numbers(b));
  for (var i = 0; i < left.length || i < right.length; i++) {
    final difference = (i < left.length ? left[i] : 0) - (i < right.length ? right[i] : 0);
    if (difference != 0) return difference;
  }
  return 0;
}
