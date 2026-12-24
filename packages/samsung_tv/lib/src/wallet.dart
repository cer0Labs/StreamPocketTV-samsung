import 'dart:convert';
import 'dart:typed_data';

import 'der.dart';
import 'rsa.dart';
import 'samsung_account.dart';
import 'signature.dart';
import 'x509.dart';

/// Cuántas teles se ponen en un certificado. Samsung admite 50.
const _maxDevices = 20;

const _name = 'StreamPocketTV';

/// La clave y los certificados de Samsung con los que firma este móvil. La clave se guarda para siempre: una tele solo deja
/// actualizar una app con la misma clave con la que se instaló.
class Wallet {
  Wallet({required this.key, this.author, this.distributor});

  /// La que guardó [toJson]. Falla si no se entiende.
  factory Wallet.fromJson(Map<String, Object?> json) {
    List<Certificate>? chain(String name) => switch (json[name]) {
      final List<Object?> texts => [for (final text in texts) Certificate.parse(base64.decode(text! as String))],
      _ => null,
    };
    return Wallet(
      key: RsaKey.fromDer(Uint8List.fromList(base64.decode(json['key']! as String))),
      author: chain('author'),
      distributor: chain('distributor'),
    );
  }

  Map<String, Object?> toJson() => {'key': base64.encode(key.toDer()), 'author': ?_texts(author), 'distributor': ?_texts(distributor)};

  final RsaKey key;

  /// Quién firma la app, y en qué teles se puede instalar. Cada certificado va seguido del de quien lo emitió.
  List<Certificate>? author;
  List<Certificate>? distributor;

  /// Con qué firmar para la tele [device] sin volver a entrar en Samsung, o nulo si hay que entrar.
  SigningProfile? profileFor(String device, DateTime now) {
    final (author, distributor) = (this.author, this.distributor);
    if (author == null || distributor == null) return null;
    final isForIt = distributor.first.devices.any((each) => each.toLowerCase() == device.toLowerCase());
    final profile = SigningProfile(author: Signer509(key, author), distributor: Signer509(key, distributor));
    return isForIt && now.isBefore(profile.validUntil) ? profile : null;
  }

  /// Tira los certificados, para pedirlos otra vez. La clave no: con ella está firmado lo que ya hay en las teles.
  void forget() => author = distributor = null;

  /// Pide a Samsung lo que falte para firmar para la tele [device]. Los certificados valen un año; al renovarlos se usa la misma
  /// clave, que es lo que mira la tele al actualizar (`IsSameAuthor`, en `app-installers` de Tizen 6.5 en adelante).
  Future<SigningProfile> renew(String device, SamsungLogin login, SamsungCertificates samsung, DateTime now) async {
    if (author == null || now.isAfter(author!.first.validUntil)) {
      author = _checked(await samsung.author(_pem(authorRequest(key, _name)), login));
    }
    // Esta tele y las que ya tuviera: con un certificado basta para todas.
    final devices = {device, ...?distributor?.first.devices}.take(_maxDevices).toList();
    distributor = _checked(await _distributor(devices, login, samsung));
    return profileFor(device, now) ?? (throw const SamsungException(SamsungProblem.refused, 'el certificado no es para esta tele'));
  }

  /// Se pide sin el correo de la cuenta, como hace el código que ha publicado Samsung: así no viaja dentro del paquete, y valen también
  /// las cuentas que no lo tienen. Si no lo admite, con él, que es como lo han hecho siempre las otras herramientas.
  Future<List<Certificate>> _distributor(List<String> devices, SamsungLogin login, SamsungCertificates samsung) async {
    Future<List<Certificate>> ask(String email) =>
        samsung.distributor(_pem(distributorRequest(key, email: email, devices: devices)), login);
    try {
      return await ask('');
    } on SamsungException catch (error) {
      final canInsist = error.problem == SamsungProblem.refused && RegExp(r'^[\x21-\x7e]+$').hasMatch(login.email);
      if (!canInsist) rethrow;
      return ask(login.email);
    }
  }

  static List<String>? _texts(List<Certificate>? chain) => chain?.map((certificate) => base64.encode(certificate.der)).toList();

  static Uint8List _pem(Uint8List request) => utf8.encode(encodePem(request, 'CERTIFICATE REQUEST'));

  List<Certificate> _checked(List<Certificate> chain) {
    if (!sameBytes(chain.first.publicKeyInfo, key.publicKeyInfo)) throw const SamsungException(SamsungProblem.refused, 'es de otra clave');
    return chain;
  }
}
