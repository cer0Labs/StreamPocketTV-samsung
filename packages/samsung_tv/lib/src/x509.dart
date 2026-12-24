import 'dart:convert';
import 'dart:typed_data';

import 'der.dart';
import 'rsa.dart';

const _commonName = '2.5.4.3';
const _country = '2.5.4.6';
const _locality = '2.5.4.7';
const _state = '2.5.4.8';
const _organization = '2.5.4.10';
const _unit = '2.5.4.11';
const _email = '1.2.840.113549.1.9.1';
const _extensionRequest = '1.2.840.113549.1.9.14';
const _subjectAlternativeName = '2.5.29.17';
const _sha256WithRsa = '1.2.840.113549.1.1.11';

const _devicePrefix = 'URN:tizen:deviceid=';

/// Un certificado, con lo que hace falta saber de él.
class Certificate {
  Certificate._(this.der, this._fields);

  /// Lee [bytes], que pueden venir en DER o en PEM. Con varios, el primero.
  factory Certificate.parse(Uint8List bytes) {
    final der = decodePem(latin1.decode(bytes), 'CERTIFICATE') ?? bytes;
    final root = DerNode.parse(der);
    final fields = root.children.first.children;
    // La versión, que va la primera, es opcional.
    return Certificate._(root.encoded, fields.first.tag == 0xa0 ? fields.sublist(1) : fields);
  }

  /// Todos los que hay en [pem], en su orden.
  static List<Certificate> parseAll(String pem) => [
    for (final match in RegExp('-----BEGIN CERTIFICATE-----[^-]+-----END CERTIFICATE-----').allMatches(pem))
      Certificate.parse(utf8.encode(match.group(0)!)),
  ];

  /// El certificado entero.
  final Uint8List der;
  final List<DerNode> _fields;

  Uint8List get _issuer => _fields[2].encoded;
  Uint8List get subject => _fields[4].encoded;

  /// El nombre de su dueño, como «Tizen Developers CA».
  String get name => [
    for (final part in _fields[4].children.expand((set) => set.children))
      if (part.children.first.isOid(_commonName)) part.children.last.asText,
  ].join();
  Uint8List get publicKeyInfo => _fields[5].encoded;

  /// Desde cuándo y hasta cuándo vale.
  DateTime get validFrom => _fields[3].children[0].asTime;
  DateTime get validUntil => _fields[3].children[1].asTime;

  /// Si lo emitió el dueño de [other].
  bool isIssuedBy(Certificate other) => sameBytes(_issuer, other.subject);

  /// Las teles que nombra: un certificado de Samsung solo vale en ellas.
  late final Set<String> devices = {
    for (final name in _alternativeNames)
      if (name.toUpperCase().startsWith(_devicePrefix.toUpperCase())) name.substring(_devicePrefix.length).trim(),
  };

  Iterable<String> get _alternativeNames sync* {
    for (final field in _fields.where((field) => field.tag == 0xa3)) {
      for (final extension in field.children.single.children) {
        if (!extension.children.first.isOid(_subjectAlternativeName)) continue;
        yield* DerNode.parse(extension.children.last.content).children.map((name) => name.asText);
      }
    }
  }
}

/// La petición del certificado de autor: dice quién firma la app.
Uint8List authorRequest(RsaKey key, String name) =>
    _request(key, [(_country, ''), (_state, ''), (_locality, ''), (_organization, ''), (_unit, ''), (_commonName, name)]);

/// La petición del certificado de distribuidor: dice en qué teles se puede instalar. [email] puede ir vacío.
Uint8List distributorRequest(RsaKey key, {required String email, required Iterable<String> devices}) {
  Uint8List uri(String text) => Der.value(0x86, ascii.encode(text));
  final names = Der.sequence([uri('URN:tizen:packageid='), for (final device in devices) uri('$_devicePrefix$device')]);
  final extensions = Der.sequence([
    Der.sequence([Der.oid(_subjectAlternativeName), Der.octetString(names)]),
  ]);
  return _request(
    key,
    email.isEmpty
        ? [(_commonName, 'TizenSDK')]
        : [(_commonName, 'TizenSDK'), (_unit, ''), (_organization, ''), (_locality, ''), (_state, ''), (_country, ''), (_email, email)],
    attributes: Der.sequence([
      Der.oid(_extensionRequest),
      Der.set([extensions]),
    ]),
  );
}

Uint8List _request(RsaKey key, List<(String, String)> subject, {Uint8List? attributes}) {
  final info = Der.sequence([
    Der.integer(BigInt.zero),
    _name(subject),
    key.publicKeyInfo,
    if (attributes != null) Der.context(0, attributes),
  ]);
  return _signed(info, key);
}

/// Emite un certificado para [publicKeyInfo], firmado con [issuerKey]. Solo lo hace la tele de mentira.
Certificate issueCertificate({
  required Uint8List publicKeyInfo,
  required Uint8List subject,
  required Uint8List issuer,
  required RsaKey issuerKey,
  required DateTime from,
  required DateTime until,
  required List<(String, Uint8List)> extensions,
}) {
  final info = Der.sequence([
    Der.context(0, Der.integer(BigInt.two)),
    // El número de serie: la hora, como hace Tizen Studio.
    Der.integer(BigInt.from(DateTime.now().millisecondsSinceEpoch)),
    _sha256Algorithm,
    issuer,
    Der.sequence([Der.time(from), Der.time(until)]),
    subject,
    publicKeyInfo,
    if (extensions.isNotEmpty)
      Der.context(
        3,
        Der.sequence([
          for (final (oid, content) in extensions) Der.sequence([Der.oid(oid), Der.octetString(content)]),
        ]),
      ),
  ]);
  return Certificate.parse(_signed(info, issuerKey));
}

final _sha256Algorithm = Der.sequence([Der.oid(_sha256WithRsa), Der.nothing()]);

Uint8List _signed(Uint8List info, RsaKey key) => Der.sequence([info, _sha256Algorithm, Der.bitString(key.signSha256(info))]);

Uint8List _name(List<(String, String)> parts) => Der.sequence([
  for (final (oid, text) in parts)
    Der.set([
      Der.sequence([
        Der.oid(oid),
        switch (oid) {
          _country => Der.printableString(text),
          _email => Der.ia5String(text),
          _ => Der.utf8String(text),
        },
      ]),
    ]),
]);
