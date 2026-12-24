import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'der.dart';

const _rsaEncryption = '1.2.840.113549.1.1.1';

/// El exponente público de siempre. No se le pregunta a la librería: lo recalcula, y puede salirle otro equivalente pero enorme.
final _publicExponent = BigInt.from(65537);

/// Una clave RSA con su parte privada: con ella se firma.
class RsaKey {
  RsaKey._(this._private);

  /// Hace una clave nueva de 2048 bits. Tarda de uno a varios segundos: mejor en otro isolate. Con [seed] sale siempre la misma:
  /// solo para los tests.
  factory RsaKey.generate({Uint8List? seed}) {
    final secure = Random.secure();
    final random = FortunaRandom()..seed(KeyParameter(seed ?? Uint8List.fromList(List.generate(32, (_) => secure.nextInt(256)))));
    final generator = RSAKeyGenerator()..init(ParametersWithRandom(RSAKeyGeneratorParameters(_publicExponent, 2048, 64), random));
    return RsaKey._(generator.generateKeyPair().privateKey);
  }

  /// La que guardó [toDer].
  factory RsaKey.fromDer(Uint8List der) {
    final parts = DerNode.parse(der).children;
    if (parts[2].asInteger != _publicExponent) throw const FormatException('Clave con un exponente que no es el de siempre');
    return RsaKey._(RSAPrivateKey(parts[1].asInteger, parts[3].asInteger, parts[4].asInteger, parts[5].asInteger));
  }

  final RSAPrivateKey _private;

  /// La clave entera en PKCS#1, para guardarla.
  Uint8List toDer() {
    final (d, p, q) = (_private.privateExponent!, _private.p!, _private.q!);
    return Der.sequence([
      Der.integer(BigInt.zero),
      Der.integer(_private.modulus!),
      Der.integer(_publicExponent),
      Der.integer(d),
      Der.integer(p),
      Der.integer(q),
      Der.integer(d % (p - BigInt.one)),
      Der.integer(d % (q - BigInt.one)),
      Der.integer(q.modInverse(p)),
    ]);
  }

  /// La parte pública, como va en un certificado.
  Uint8List get publicKeyInfo => Der.sequence([
    Der.sequence([Der.oid(_rsaEncryption), Der.nothing()]),
    Der.bitString(publicKey),
  ]);

  /// La parte pública a secas.
  Uint8List get publicKey => Der.sequence([Der.integer(_private.modulus!), Der.integer(_publicExponent)]);

  /// Firma [data] con SHA-256, para los certificados.
  Uint8List signSha256(Uint8List data) => _sign('SHA-256/RSA', data);

  /// Firma [data] con SHA-512, para los paquetes.
  Uint8List signSha512(Uint8List data) => _sign('SHA-512/RSA', data);

  /// Si [signature] es la firma de [data] hecha con SHA-512 por la clave cuya parte pública es [publicKeyInfo].
  static bool verifySha512(Uint8List publicKeyInfo, Uint8List data, Uint8List signature) {
    final numbers = DerNode.parse(Uint8List.sublistView(DerNode.parse(publicKeyInfo).children[1].content, 1)).children;
    final public = RSAPublicKey(numbers[0].asInteger, numbers[1].asInteger);
    try {
      return (Signer('SHA-512/RSA')..init(false, PublicKeyParameter<RSAPublicKey>(public))).verifySignature(data, RSASignature(signature));
    } on ArgumentError {
      // No mide lo que tiene que medir.
      return false;
    }
  }

  Uint8List _sign(String algorithm, Uint8List data) {
    final signer = Signer(algorithm)..init(true, PrivateKeyParameter<RSAPrivateKey>(_private));
    return (signer.generateSignature(data) as RSASignature).bytes;
  }
}
