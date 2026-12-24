import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'der.dart';
import 'rsa.dart';
import 'x509.dart';
import 'zip.dart';

const _dsig = 'http://www.w3.org/2000/09/xmldsig#';
const _properties = 'http://www.w3.org/2009/xmldsig-properties';
const _widgets = 'http://www.w3.org/ns/widgets-digsig#';
const _sha512 = 'http://www.w3.org/2001/04/xmlenc#sha512';

const _authorFile = 'author-signature.xml';
const _distributorFile = 'signature1.xml';
const _authorId = 'AuthorSignature';

/// Quién firma: su clave y su certificado, seguido del de quien lo emitió.
class Signer509 {
  const Signer509(this.key, this.chain);

  final RsaKey key;
  final List<Certificate> chain;
}

/// Los dos que firman un paquete. El autor dice de quién es la app; el distribuidor, en qué teles se puede instalar.
class SigningProfile {
  const SigningProfile({required this.author, required this.distributor});

  final Signer509 author;
  final Signer509 distributor;

  /// Desde cuándo valen los dos certificados. La tele los rechaza antes.
  DateTime get validFrom => _latest(author.chain.first.validFrom, distributor.chain.first.validFrom);

  /// Hasta cuándo.
  DateTime get validUntil => _earliest(author.chain.first.validUntil, distributor.chain.first.validUntil);
}

DateTime _latest(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
DateTime _earliest(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

/// Firma un paquete como lo hace Tizen Studio: el autor firma todos los ficheros, y el distribuidor, esos y la firma del autor.
/// Las firmas que ya hubiera se quitan. Falla si algún fichero tiene un nombre raro.
Uint8List signPackage(Uint8List package, SigningProfile profile) {
  final files = unzip(package).where((file) => !isSignature(file.name)).toList();
  // La tele lee cada nombre como una dirección web: un espacio, un acento o un «%» no serían el mismo nombre.
  final odd = files.where((file) => !RegExp(r'^[A-Za-z0-9._/@~+-]+$').hasMatch(file.name)).firstOrNull;
  if (odd != null) throw FormatException('Nombre no admitido en un paquete: ${odd.name}');
  final author = (name: _authorFile, content: _signatureOf(_authorId, 'author', files, profile.author));
  final distributor = (
    name: _distributorFile,
    content: _signatureOf('DistributorSignature', 'distributor', [author, ...files], profile.distributor),
  );
  return zip([author, distributor, ...files]);
}

/// La clave pública de quien firmó [package] como autor con [signPackage]. Nula si no está firmado o si alguien lo ha tocado después: se
/// vuelve a escribir lo que se firmó a partir de los ficheros que hay ahora, y si algo es distinto la firma no vale.
Uint8List? authorOf(Uint8List package) {
  try {
    final files = unzip(package);
    final signature = utf8.decode(files.firstWhere((file) => file.name == _authorFile).content);
    Uint8List read(String element) =>
        base64.decode(RegExp('<$element>([^<]*)</$element>').firstMatch(signature)!.group(1)!.replaceAll(RegExp(r'\s'), ''));
    final key = Certificate.parse(read('X509Certificate')).publicKeyInfo;
    final signed = _signedInfo(_propertiesOf(_authorId, 'author'), files.where((file) => !isSignature(file.name)));
    return RsaKey.verifySha512(key, signed.canonical(), read('SignatureValue')) ? key : null;
  } catch (_) {
    // Lo que no se entiende no está firmado por nadie.
    return null;
  }
}

/// Si [name] es una de las firmas de un paquete.
bool isSignature(String name) => name == _authorFile || RegExp(r'^signature\d+\.xml$').hasMatch(name);

/// La firma de [files] en XML. Lo que se firma se escribe dos veces: en el fichero y en la forma exacta («canónica») que
/// calculará la tele al comprobarlo. La única diferencia es cómo se cierran las etiquetas vacías y dónde va el espacio de nombres.
Uint8List _signatureOf(String id, String role, List<PackageFile> files, Signer509 signer) {
  final properties = _propertiesOf(id, role);
  final signedInfo = _signedInfo(properties, files);
  final signature = _Element(
    'Signature',
    {'Id': id, 'xmlns': _dsig},
    [
      signedInfo,
      _Element('SignatureValue', const {}, [_Text(base64.encode(signer.key.signSha512(signedInfo.canonical())))]),
      _Element('KeyInfo', const {}, [
        _Element('X509Data', const {}, [
          for (final certificate in signer.chain) _Element('X509Certificate', const {}, [_Text('\n${wrapBase64(certificate.der, 76)}\n')]),
        ]),
      ]),
      properties,
    ],
  );
  return utf8.encode(signature.write());
}

_Element _propertiesOf(String id, String role) => _Element(
  'Object',
  {'Id': 'prop'},
  [
    _Element(
      'SignatureProperties',
      {'xmlns:dsp': _properties},
      [
        _property(id, 'profile', _Element('dsp:Profile', {'URI': '${_widgets}profile'}, const [], true)),
        _property(id, 'role', _Element('dsp:Role', {'URI': '${_widgets}role-$role'}, const [], true)),
        _property(id, 'identifier', _Element('dsp:Identifier', const {}, const [], true)),
      ],
    ),
  ],
);

/// Lo que se firma: la huella de cada fichero y la de [properties].
_Element _signedInfo(_Element properties, Iterable<PackageFile> files) => _Element('SignedInfo', const {}, [
  _Element('CanonicalizationMethod', {'Algorithm': 'http://www.w3.org/2001/10/xml-exc-c14n#'}),
  _Element('SignatureMethod', {'Algorithm': 'http://www.w3.org/2001/04/xmldsig-more#rsa-sha512'}),
  for (final file in files) _reference(file.name, file.content),
  _reference('#prop', properties.canonical(), transform: 'http://www.w3.org/2006/12/xml-c14n11'),
]);

_Element _property(String target, String id, _Element content) =>
    _Element('SignatureProperty', {'Id': id, 'Target': '#$target'}, [content]);

_Element _reference(String uri, Uint8List content, {String? transform}) => _Element(
  'Reference',
  {'URI': uri},
  [
    if (transform != null)
      _Element('Transforms', const {}, [
        _Element('Transform', {'Algorithm': transform}),
      ]),
    _Element('DigestMethod', {'Algorithm': _sha512}),
    _Element('DigestValue', const {}, [_Text(base64.encode(SHA512Digest().process(content)))]),
  ],
);

sealed class _Node {
  const _Node();

  String write({bool isCanonical = false});
}

class _Text extends _Node {
  const _Text(this.text);

  final String text;

  @override
  String write({bool isCanonical = false}) => text;
}

class _Element extends _Node {
  const _Element(this.name, this.attributes, [this.children = const [], this.isNeverShort = false]) : super();

  final String name;
  final Map<String, String> attributes;
  final List<_Node> children;

  /// Si se escribe siempre con su etiqueta de cierre, aunque esté vacío.
  final bool isNeverShort;

  /// Como la calcula la tele: suelta, con el espacio de nombres que hereda del documento y las etiquetas sin abreviar.
  Uint8List canonical() => utf8.encode(_Element(name, {'xmlns': _dsig, ...attributes}, children).write(isCanonical: true));

  @override
  String write({bool isCanonical = false}) {
    final start = '<$name${[for (final MapEntry(:key, :value) in attributes.entries) ' $key="${_escape(value)}"'].join()}';
    if (children.isEmpty && !isCanonical && !isNeverShort) return '$start />';
    return '$start>${children.map((child) => child.write(isCanonical: isCanonical)).join()}</$name>';
  }
}

String _escape(String value) => value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('"', '&quot;');
