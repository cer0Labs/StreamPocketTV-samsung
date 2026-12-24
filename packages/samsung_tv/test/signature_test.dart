import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:samsung_tv/samsung_tv.dart';
import 'package:samsung_tv/src/der.dart';
import 'package:samsung_tv/src/signature.dart';
import 'package:samsung_tv/src/x509.dart';
import 'package:samsung_tv/src/zip.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  // Una clave y unos certificados hechos para esto, con los que firmó también la herramienta original.
  final key = RsaKey.fromDer(decodePem(File('test/data/clave-de-prueba.pem').readAsStringSync(), 'RSA PRIVATE KEY')!);
  final signer = Signer509(key, Certificate.parseAll(File('test/data/certificados-de-prueba.pem').readAsStringSync()));
  final profile = SigningProfile(author: signer, distributor: signer);

  test('firma exactamente igual que la herramienta original', () {
    final (mine, original) = (unzip(signPackage(sampleBytes, profile)), unzip(sampleSignedBytes));
    expect(mine.map((file) => file.name), original.map((file) => file.name));
    for (final (index, file) in mine.indexed) {
      expect(sameBytes(file.content, original[index].content), isTrue, reason: file.name);
    }
  });

  test('un paquete ya firmado se vuelve a firmar sin arrastrar las firmas de antes', () {
    expect(signPackage(sampleSignedBytes, profile), signPackage(sampleBytes, profile));
  });

  test('no firma un fichero con un nombre que la tele leería de otra manera', () {
    for (final name in ['con espacio.js', 'año.js', 'a%20b.js', 'a&b.js']) {
      final package = zip([...unzip(sampleBytes), (name: name, content: Uint8List(0))]);
      expect(() => signPackage(package, profile), throwsFormatException, reason: name);
    }
  });

  test('sabe quién firmó un paquete, y si alguien lo ha tocado después', () {
    final signed = signPackage(sampleBytes, profile);
    expect(authorOf(signed), key.publicKeyInfo);
    // El que firmó la herramienta original, con la misma clave.
    expect(authorOf(sampleSignedBytes), key.publicKeyInfo);
    expect(authorOf(signPackage(sampleBytes, sdk.profile(testKey))), testKey.publicKeyInfo);
    expect(authorOf(sampleBytes), isNull);
    expect(authorOf(utf8.encode('esto no es un paquete')), isNull);

    final files = unzip(signed);
    final changed = [for (final file in files) file.name == 'index.html' ? (name: file.name, content: Uint8List(1)) : file];
    expect(authorOf(zip(changed)), isNull);
    expect(authorOf(zip([...files, (name: 'otro.js', content: Uint8List(1))])), isNull);
    expect(authorOf(zip(files.where((file) => file.name != 'index.html').toList())), isNull);
    // Otra clave con el certificado bueno puesto delante.
    final forged = signPackage(sampleBytes, SigningProfile(author: Signer509(testKey, signer.chain), distributor: signer));
    expect(authorOf(forged), isNull);
  });

  group('ZIP', () {
    test('lo que se guarda es lo que se lee', () {
      final files = [
        (name: 'config.xml', content: Uint8List.fromList(utf8.encode('<widget/>'))),
        (name: 'vacio', content: Uint8List(0)),
        (name: 'carpeta/ñ.bin', content: Uint8List.fromList(List.generate(200000, (index) => index * index & 0xff))),
      ];
      final read = unzip(zip(files));
      expect(read.map((file) => file.name), files.map((file) => file.name));
      for (final (index, file) in read.indexed) {
        expect(file.content, files[index].content);
      }
    });

    test('uno roto se dice que está roto', () {
      final broken = Uint8List.fromList(sampleBytes);
      broken[60] ^= 0xff;
      expect(() => unzip(broken), throwsFormatException);
      expect(() => unzip(Uint8List.sublistView(sampleBytes, 0, 200)), throwsFormatException);
      expect(() => unzip(Uint8List(0)), throwsFormatException);
    });
  });

  group('paquete', () {
    test('dice quién es, qué versión y qué tele necesita', () {
      expect((sample.appId, sample.version, sample.requiredTizen), ('AbCdEf0123.Muestra', '1.2.3', '6.5'));
      expect(sample.isSigned, isFalse);
      expect(TvPackage.read(sampleSignedBytes).isSigned, isTrue);
    });

    test('un ZIP cualquiera no es un paquete', () {
      expect(() => TvPackage.read(zip([(name: 'foto.jpg', content: Uint8List(3))])), throwsFormatException);
      expect(() => TvPackage.read(zip([(name: 'config.xml', content: utf8.encode('<widget version="1.0">'))])), throwsFormatException);
    });

    test('se le puede cambiar el identificador, y lo demás queda igual', () {
      final other = sample.withPackage('ZyXwVu9876');
      expect((other.appId, other.version, other.requiredTizen), ('ZyXwVu9876.Muestra', '1.2.3', '6.5'));
      final config = utf8.decode(unzip(other.bytes).first.content);
      expect(config, contains('package="ZyXwVu9876"'));
      expect(config, isNot(contains('AbCdEf0123')));
      expect(() => sample.withPackage('corto'), throwsArgumentError);
      // La firma ya no valdría.
      expect(TvPackage.read(sampleSignedBytes).withPackage('ZyXwVu9876').isSigned, isFalse);
    });

    test('la huella es la de siempre', () {
      expect(sha256Of(utf8.encode('abc')), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });

    test('las versiones se comparan por números', () {
      expect(compareVersions('1.10.0', '1.9.9'), isPositive);
      expect(compareVersions('0.1.0', '0.1.0'), isZero);
      expect(compareVersions('6.5', '6.5.0'), isZero);
      expect(compareVersions('6.0', '6.5'), isNegative);
      expect(compareVersions('', '0.1'), isNegative);
    });
  });
}
