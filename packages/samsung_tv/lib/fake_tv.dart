/// Una tele Samsung de mentira, para probar sin una de verdad. No forma parte de la app.
///
/// Imita lo que se sabe de las reales: sus contestaciones (`test/`), el protocolo de `sdbd` y las reglas con las que Tizen acepta
/// una firma (`cert-svc`, `BaseValidator.cpp`, que es código abierto). Lo que haga bien aquí hay que verlo también en una tele.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'src/authorities.dart';
import 'src/der.dart';
import 'src/fake_menu.dart';
import 'src/fake_xml.dart';
import 'src/package.dart';
import 'src/rsa.dart';
import 'src/signature.dart';
import 'src/x509.dart';
import 'src/zip.dart';

export 'src/fake_menu.dart';

/// Cómo se despide una tele al acabar de instalar. De verdad se han visto las tres maneras.
enum FakeGoodbye {
  /// Cierra el canal, como tiene que ser.
  polite,

  /// No lo cierra nunca.
  never,

  /// Corta la conexión entera.
  abrupt,
}

/// Una app instalada en la tele de mentira.
class FakeApp {
  FakeApp({required this.version, required this.author});

  final String version;

  /// La clave pública de quien la firmó: la tele no deja actualizarla con otra.
  final Uint8List author;
}

/// La tele de mentira. Se crea con [start] y se maneja como lo haría una persona: [writeAddress], [restart], [switchOff]…
class FakeTv {
  FakeTv._(
    this._info,
    this._remote,
    this._installPort, {
    required this.name,
    required this.tizen,
    required this.year,
    required this.deviceId,
  });

  /// Enciende una tele en [address]. Con un puerto 0 se elige uno libre.
  static Future<FakeTv> start({
    String name = 'Tele del salón',
    String tizen = '7.0',
    int year = 2023,
    String deviceId = '2DCKJITTLDPSA',
    InternetAddress? address,
    int infoPort = 0,
    int installPort = 0,
    int? remotePort,
  }) async {
    final host = address ?? InternetAddress.loopbackIPv4;
    final info = await HttpServer.bind(host, infoPort);
    final remote = remotePort == null ? null : await HttpServer.bindSecure(host, remotePort, _identity());
    final tv = FakeTv._(info, remote, installPort, name: name, tizen: tizen, year: year, deviceId: deviceId);
    info.listen(tv._answerInfo);
    remote?.listen(tv._answerRemote);
    return tv;
  }

  final HttpServer _info;
  final HttpServer? _remote;
  int _installPort;
  ServerSocket? _installer;
  final _connections = <Socket>{};
  final _remotes = <WebSocket>{};

  final String name;
  final String tizen;
  final int year;

  /// Su identificador de Samsung (DUID), el de los certificados. En la red da otro.
  final String deviceId;
  static const _networkId = 'uuid:00000000-0000-4000-8000-000000000000';

  final apps = <String, FakeApp>{};
  final launched = <String>[];

  /// Las teclas que le han llegado del móvil.
  final keys = <String>[];

  /// Lo que se ve en ella.
  late final menu = FakeMenu(
    onAccept: (isOn, boxes) {
      isDeveloperOn = isOn;
      developerHost = boxes.join('.');
    },
  );

  /// Si no cuenta los cambios hasta reiniciarse: no se sabe si las de verdad lo hacen.
  bool tellsLate = false;
  var _told = (isOn: false, host: '');

  /// Lo que se le ha copiado y no se ha borrado.
  final files = <String, Uint8List>{};

  /// Lo que dice de sí misma: su idioma, si es una The Frame y, al final del modelo, si se ha puesto al día (`_T10`).
  String language = 'es_ES';
  bool isFrame = false;
  String upgrade = '';

  bool isDeveloperOn = false;
  String developerHost = '';
  bool isAwake = true;

  /// Si tiene la red: apagada del todo, no.
  bool isOnline = true;

  /// Lo que contesta a «¿permites este móvil?»: verdadero, falso o, si nadie contesta, nulo.
  bool? allowsRemote = true;

  /// Si ya no reconoce los pases que dio.
  bool forgetsPass = false;

  /// Si, después de decir que sí al móvil, rechaza todas sus teclas.
  bool rejectsKeys = false;

  /// El reloj de la tele.
  DateTime Function() clock = DateTime.now;

  /// Si puede comprobar certificados por internet.
  bool hasInternet = true;
  bool hasSpace = true;

  /// Con qué dirección ve a cada aparato. Un emulador de Android llega desde la de este PC, y no desde la suya.
  String Function(String address) seenAs = (address) => address;

  /// Si, siendo anterior a Tizen 7, admite la firma hecha con el SDK de Tizen.
  bool trustsHome = true;

  /// Los emisores de certificados de Samsung de los que se fía.
  List<Certificate> samsungIssuers = [samsungAuthorCa, samsungDistributorCa];

  /// Cuántas conexiones cierra nada más abrirlas, como hacen a veces las reales.
  int dropsNext = 0;

  /// Los identificadores de paquete que tiene reservados para quien firmó antes.
  final blocked = <String>{};

  /// Lo que escribe antes de su identificador: lo hacen las de 32 a 43 pulgadas de 2025.
  String warning = '';

  /// Si no instala nada hasta que se la reinicie: pasa a veces al quitar una copia de antes.
  bool needsRestart = false;
  FakeGoodbye goodbye = FakeGoodbye.polite;

  /// Lo que tarda en cada paso de la instalación.
  Duration stepTime = Duration.zero;

  int get infoPort => _info.port;
  int get installPort => _installPort;
  int? get remotePort => _remote?.port;

  /// Enciende el modo desarrollador y escribe [host] en «Host PC IP». No hace efecto hasta reiniciarla.
  void writeAddress(String host) {
    isDeveloperOn = true;
    developerHost = host;
  }

  /// La reinicia de verdad: se va de la red, y al volver atiende en el puerto de instalar.
  Future<void> restart({Duration time = Duration.zero}) async {
    await stopInstaller();
    _dropRemotes();
    isOnline = false;
    await Future<void>.delayed(time);
    // La prueba puede haber acabado mientras se reiniciaba.
    if (_isStopped) return;
    isOnline = isAwake = true;
    needsRestart = false;
    _told = (isOn: isDeveloperOn, host: developerHost);
    menu.reset();
    if (!isDeveloperOn) return;
    final installer = await ServerSocket.bind(_info.address, _installPort);
    if (_isStopped) return installer.close().then((_) {});
    _installer = installer;
    _installPort = installer.port;
    installer.listen(_acceptInstaller);
  }

  /// La apaga y la enciende con el mando, sin reiniciarla: lo que hace todo el mundo la primera vez.
  void switchOff() => isAwake = false;
  void switchOn() => isAwake = true;

  bool _isStopped = false;

  /// La quita del todo.
  Future<void> stop() async {
    _isStopped = true;
    await stopInstaller();
    _dropRemotes();
    await _info.close(force: true);
    await _remote?.close(force: true);
  }

  void _dropRemotes() {
    for (final remote in _remotes) {
      remote.close().ignore();
    }
    _remotes.clear();
  }

  /// Deja de atender a quien quiera instalar, como al dormirse.
  Future<void> stopInstaller() async {
    await _installer?.close();
    _installer = null;
    for (final connection in _connections.toList()) {
      connection.destroy();
    }
  }

  Future<void> _answerInfo(HttpRequest request) async {
    if (!isOnline) {
      (await request.response.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    request.response.headers.contentType = ContentType.json;
    if (request.uri.path.startsWith('/api/v2/applications/')) {
      final id = request.uri.pathSegments.last;
      final app = apps[id];
      if (app == null) request.response.statusCode = HttpStatus.notFound;
      request.response.write(
        jsonEncode(
          app == null
              ? {'code': 404, 'message': 'Not found error.'}
              : {'id': id, 'name': '', 'running': false, 'version': app.version, 'visible': false},
        ),
      );
      return request.response.close().then((_) {});
    }
    final (:isOn, :host) = tellsLate ? _told : (isOn: isDeveloperOn, host: developerHost);
    request.response.write(
      jsonEncode({
        'device': {
          'FrameTVSupport': '$isFrame',
          'Language': language,
          'OS': 'Tizen',
          'PowerState': isAwake ? 'on' : 'standby',
          'TokenAuthSupport': 'true',
          'description': 'Samsung DTV RCR',
          'developerIP': host.isEmpty ? '0.0.0.0' : host,
          'developerMode': isOn ? '1' : '0',
          'id': _networkId,
          'model': '${year % 100}_KANTSU2E_UHD$upgrade',
          'modelName': 'UE43BU8000KXXC',
          'name': '[TV] $name',
          'networkType': 'wireless',
          'resolution': '3840x2160',
          'type': 'Samsung SmartTV',
        },
        'id': _networkId,
        'name': '[TV] $name',
        'type': 'Samsung SmartTV',
        'version': '2.0.25',
      }),
    );
    await request.response.close();
  }

  Future<void> _answerRemote(HttpRequest request) async {
    final socket = await WebSocketTransformer.upgrade(request);
    _remotes.add(socket);
    final pass = request.uri.queryParameters['token'];
    final isKnown = pass == _pass;
    void say(String event, [Map<String, Object?> data = const {}]) => socket.add(jsonEncode({'event': event, 'data': data}));
    // Las de 2022 mandan antes otras cosas que no vienen a cuento.
    say('ms.remote.touchEnable');
    if (pass != null && !isKnown && forgetsPass) {
      say('ms.channel.unauthorized');
      return socket.close();
    }
    if (allowsRemote ?? isKnown) {
      say('ms.channel.connect', {'token': _pass, 'id': 'x', 'clients': <Object?>[]});
    } else if (allowsRemote == false) {
      say('ms.channel.unauthorized');
      return socket.close();
    }
    await for (final message in socket) {
      if (jsonDecode('$message') case {'params': {'Cmd': final String action, 'DataOfCmd': final String key}}) {
        keys.add(action == 'Click' ? key : '$action $key');
        if (rejectsKeys) {
          say('ms.error', {'message': 'No Authorized'});
        } else if (action != 'Release') {
          menu.press(key, isPhone: true);
        }
      }
    }
  }

  static const _pass = '48213377';

  void _acceptInstaller(Socket socket) {
    // Lo que hace una de verdad: escucha a todos, pero cuelga a quien no es su «Host PC IP».
    if (seenAs(socket.remoteAddress.address) != developerHost || dropsNext > 0) {
      if (dropsNext > 0) dropsNext--;
      return socket.destroy();
    }
    _connections.add(socket);
    _FakeInstaller(this, socket);
    unawaited(socket.done.catchError((_) => null).whenComplete(() => _connections.remove(socket)));
  }

  /// Contesta a [command] con las líneas que diría una tele.
  Stream<String> _run(String command) async* {
    final words = command.trim().split(' ');
    switch (words) {
      case ['0', 'getduid']:
        yield '$warning$deviceId\n';
      case ['0', 'vd_applist']:
        yield _appList();
      case ['0', 'vd_appinstall', final id, final path]:
        yield* _install(id, path);
      case ['0', 'vd_appuninstall', final id]:
        yield apps.remove(id) == null ? 'app_id[$id] uninstall failed[132]\n' : 'app_id[$id] uninstall completed\n';
      case ['0', 'was_execute', final id]:
        yield 'launch app $id\n';
        if (apps.containsKey(id)) {
          launched.add(id);
          yield 'app_id[$id] launch start\napp_id[$id] launched\n';
        } else {
          yield 'app_id[$id] launch failed[400]\n';
        }
      case ['0', 'rmfile']:
        files.clear();
      default:
        yield 'closed';
    }
  }

  String _appList() {
    const line = '---------------------------------------------------------------------------------------------';
    String field(String name, String value) => '--------------${name.padRight(36)}=$value-------------';
    return [
      'get app list...',
      'apps count: ${apps.length + 1}',
      line,
      field('app_id', '3201907018807'),
      field('app_title', 'Netflix'),
      field('app_version', '70.23.15090'),
      field('app_tizen_id', 'org.tizen.netflix-app'),
      line,
      for (final MapEntry(key: id, value: app) in apps.entries) ...[
        line,
        field('app_id', ''),
        field('app_title', ''),
        field('app_version', app.version),
        field('app_tizen_id', id),
        line,
      ],
      'spend time for wascmd is [82]ms\n',
    ].join('\n');
  }

  Stream<String> _install(String id, String path) async* {
    String failed(String code, [String? reason]) =>
        'app_id[$id] install failed[$code]${reason == null ? '' : ', reason: $reason'}\nspend time for wascmd is [3205]ms\n';
    yield 'app_id[$id] install start\n';
    final package = files[path];
    if (package == null || !hasSpace) {
      yield 'app_id[$id] download failed[116]\n';
      return;
    }
    if (needsRestart) {
      yield failed('118, -4', 'Operation not allowed : :Load archive info fail');
      return;
    }
    yield 'app_id[$id] installing[8]\n';
    await Future<void>.delayed(stepTime);
    final Uint8List author;
    try {
      author = _FakeValidator(this).check(unzip(package));
    } on _Rejection catch (rejection) {
      yield failed('118, -12', 'Check certificate error : :${rejection.text}:<${rejection.code}>');
      return;
    }
    if (blocked.contains(id.split('.').first)) {
      yield failed('118, -22', 'Security error : :Invalid function parameter was given:<2>');
      return;
    }
    final before = apps[id];
    if (before != null && !sameBytes(before.author, author)) {
      yield failed('118, -11', 'Author certificate not match :');
      return;
    }
    for (final percent in [30, 55, 78, 100]) {
      yield 'app_id[$id] installing[$percent]\n';
      await Future<void>.delayed(stepTime);
    }
    apps[id] = FakeApp(version: TvPackage.read(package).version, author: author);
    yield 'app_id[$id] install completed\nspend time for wascmd is [6215]ms\ncmd_ret:0\n';
  }

  static SecurityContext _identity() {
    final key = RsaKey.generate();
    final certificate = _certificate(key, 'SmartViewSDK', from: DateTime.utc(2020), until: DateTime.utc(2049));
    return SecurityContext()
      ..useCertificateChainBytes(utf8.encode(encodePem(certificate.der, 'CERTIFICATE')))
      ..usePrivateKeyBytes(utf8.encode(encodePem(key.toDer(), 'RSA PRIVATE KEY')));
  }
}

class _Rejection implements Exception {
  const _Rejection(this.text, this.code);

  final String text;
  final int code;
}

/// Comprueba las firmas de un paquete como `cert-svc`. Está escrito aparte del código que firma, para que un error en uno no lo
/// tape el otro, y acepta los paquetes que publican otros proyectos.
class _FakeValidator {
  _FakeValidator(this.tv);

  final FakeTv tv;

  static const _space = 'http://www.w3.org/2000/09/xmldsig#';
  static const _badChain = _Rejection('Invalid certificate chain with certificate in signature.', -3);
  static const _badFormat = _Rejection('Invalid format of certificate in signature.', -2);
  static const _badSignature = _Rejection(
    'Invalid signature. Signed with wrong key, changed signature file or changed certificate chain.',
    -4,
  );
  static const _unsignedFile = _Rejection('Invalid file reference. An unsinged file was found.', -5);

  /// Da la clave pública del autor, o falla con el texto que diría la tele.
  Uint8List check(List<PackageFile> files) {
    PackageFile named(String name) => files.firstWhere((file) => file.name == name, orElse: () => throw _badFormat);
    final (author, distributor) = (named('author-signature.xml'), named('signature1.xml'));
    final content = files.where((file) => file != author && file != distributor).toList();
    final byAuthor = _verify(author, content, 'AuthorSignature', 'role-author');
    final byDistributor = _verify(distributor, [author, ...content], 'DistributorSignature', 'role-distributor');

    // Los de pruebas del SDK, solo antes de Tizen 7.
    final takesTizen = tv.trustsHome && int.parse(tv.tizen.split('.').first) < 7;
    final isSamsung = tv.samsungIssuers.any(byDistributor.last.isSame);
    if (!tv.samsungIssuers.any(byAuthor.last.isSame) && !(takesTizen && byAuthor.last.name == FakeSdk.authorName)) throw _badChain;
    if (!isSamsung && !(takesTizen && byDistributor.last.name == FakeSdk.distributorName)) throw _badChain;
    if (isSamsung) {
      // Los de Samsung son estrictos con la fecha, y solo valen en las teles que nombran. Se comprueban por internet.
      if (!tv.hasInternet) throw _badFormat;
      final leaf = byDistributor.first;
      if (tv.clock().isBefore(leaf.validFrom)) throw const _Rejection('Certificate in signature is not valid yet.', -7);
      if (tv.clock().isAfter(leaf.validUntil)) throw const _Rejection('Certificate in signature is expired.', -6);
      if (!leaf.devices.contains(tv.deviceId)) throw const _Rejection('Device is not registered.', -30);
    }
    return byAuthor.first.publicKeyInfo;
  }

  List<Certificate> _verify(PackageFile signature, List<PackageFile> files, String id, String role) {
    final XmlNode root;
    final XmlNode signedInfo;
    final Map<String, XmlNode> references;
    final List<Certificate> chain;
    try {
      root = XmlNode.parse(utf8.decode(signature.content));
      signedInfo = root.first('SignedInfo');
      references = {for (final reference in signedInfo.all('Reference')) Uri.decodeComponent(reference.attributes['URI']!): reference};
      chain = [for (final certificate in root.all('X509Certificate')) Certificate.parse(base64.decode(certificate.text))];
    } on FormatException {
      throw _badFormat;
    }
    final isRight = root.name == 'Signature' && root.attributes['Id'] == id && root.first('dsp:Role').attributes['URI']!.endsWith('#$role');
    if (!isRight) throw _badFormat;

    void compare(String name, List<int> bytes) {
      final reference = references.remove(name) ?? (throw _unsignedFile);
      final digest = reference.first('DigestMethod').attributes['Algorithm']!.endsWith('sha512') ? SHA512Digest() : SHA256Digest();
      if (reference.first('DigestValue').text != base64.encode(digest.process(Uint8List.fromList(bytes)))) throw _badSignature;
    }

    for (final file in files) {
      compare(file.name, file.content);
    }
    compare('#prop', utf8.encode(root.first('Object').canonical(_space)));
    if (references.isNotEmpty) throw _badSignature;

    if (chain.length != 2 || !chain.first.isIssuedBy(chain.last)) throw _badChain;
    final algorithm = signedInfo.first('SignatureMethod').attributes['Algorithm']!.endsWith('sha512') ? 'SHA-512/RSA' : 'SHA-256/RSA';
    final value = base64.decode(root.first('SignatureValue').text);
    if (!_isSigned(utf8.encode(signedInfo.canonical(_space)), value, chain.first, algorithm)) throw _badSignature;

    // Quien emite tiene que haber firmado el certificado, y valer en la fecha en la que se comprueba: hoy o, si el final no vale
    // hoy, la mitad de su vida.
    final parts = DerNode.parse(chain.first.der).children;
    final isIssued = const [
      'SHA-1/RSA',
      'SHA-256/RSA',
      'SHA-512/RSA',
    ].any((algorithm) => _isSigned(parts[0].encoded, parts[2].content.sublist(1), chain.last, algorithm));
    if (!isIssued) throw _badChain;
    final (leaf, now) = (chain.first, tv.clock());
    final isValidToday = !now.isBefore(leaf.validFrom) && !now.isAfter(leaf.validUntil);
    final moment = isValidToday ? now : leaf.validFrom.add(leaf.validUntil.difference(leaf.validFrom) ~/ 2);
    if (moment.isBefore(chain.last.validFrom) || moment.isAfter(chain.last.validUntil)) throw _badSignature;
    return chain;
  }

  static bool _isSigned(List<int> data, List<int> signature, Certificate by, String algorithm) {
    final numbers = DerNode.parse(Uint8List.fromList(DerNode.parse(by.publicKeyInfo).children[1].content.sublist(1))).children;
    final verifier = Signer(algorithm)
      ..init(false, PublicKeyParameter<RSAPublicKey>(RSAPublicKey(numbers[0].asInteger, numbers[1].asInteger)));
    try {
      return verifier.verifySignature(Uint8List.fromList(data), RSASignature(Uint8List.fromList(signature)));
    } on ArgumentError {
      return false;
    }
  }
}

extension on Certificate {
  /// Si es el mismo certificado que [other].
  bool isSame(Certificate other) => sameBytes(der, other.der);
}

/// Un certificado a nombre de [name], que tiene la clave [key]. Si no se dice quién lo emite, se lo ha hecho él mismo.
Certificate _certificate(
  RsaKey key,
  String name, {
  required DateTime from,
  required DateTime until,
  Certificate? issuer,
  RsaKey? issuerKey,
}) {
  final subject = DerNode.parse(authorRequest(key, name)).children.first.children[1].encoded;
  return issueCertificate(
    publicKeyInfo: key.publicKeyInfo,
    subject: subject,
    issuer: issuer?.subject ?? subject,
    issuerKey: issuerKey ?? key,
    from: from,
    until: until,
    extensions: const [],
  );
}

/// El SDK de Tizen, de mentira: quienes emiten los certificados de pruebas, con los nombres y las fechas de los de verdad, que no se
/// pueden repartir.
class FakeSdk {
  static const authorName = 'Tizen Developers CA';
  static const distributorName = 'Tizen Public Distributor CA';

  /// Una sola clave para todos: hacerlas es lento.
  final _key = RsaKey.generate();

  late final authorCa = _certificate(_key, authorName, from: DateTime.utc(2012), until: DateTime.utc(2027));
  late final distributorCa = _certificate(_key, distributorName, from: DateTime.utc(2012, 10, 29), until: DateTime.utc(2022, 10, 27));
  late final _signer = _certificate(
    _key,
    'Tizen Public Distributor Signer',
    issuer: distributorCa,
    issuerKey: _key,
    from: DateTime.utc(2012, 10, 29),
    until: DateTime.utc(2022, 10, 27),
  );

  /// Con lo que firma en su PC quien hace la app, que tiene la clave [author]. El certificado de autor acaba antes que quien lo
  /// emite: así vale también después (ver `tool/bring_app.dart`).
  SigningProfile profile(RsaKey author, {DateTime? from, DateTime? until}) {
    final certificate = _certificate(
      author,
      'StreamPocketTV',
      issuer: authorCa,
      issuerKey: _key,
      from: from ?? DateTime.utc(2026),
      until: until ?? DateTime.utc(2026, 12, 31, 23, 59, 59),
    );
    return SigningProfile(author: Signer509(author, [certificate, authorCa]), distributor: Signer509(_key, [_signer, distributorCa]));
  }
}

/// El servicio de certificados de Samsung, de mentira.
class FakeSamsung {
  FakeSamsung._(this._server, this._key, this.issuers) {
    _server.listen(_answer);
  }

  static Future<FakeSamsung> start({InternetAddress? address, int port = 0}) async {
    final key = RsaKey.generate();
    Certificate issuer(String name) => _certificate(key, name, from: DateTime.utc(2025), until: DateTime.utc(2040));
    final server = await HttpServer.bind(address ?? InternetAddress.loopbackIPv4, port);
    return FakeSamsung._(server, key, [issuer('Samsung VD Author CA de mentira'), issuer('VD DEVELOPER Public CA Class de mentira')]);
  }

  final HttpServer _server;
  final RsaKey _key;

  /// Quienes emiten los de autor y los de distribuidor.
  final List<Certificate> issuers;

  /// Lo que le han pedido: la ruta y los datos, sin la petición.
  final requests = <(String, Map<String, String>)>[];

  /// Desde cuándo valen los que da, contado desde ahora.
  Duration startsIn = const Duration(minutes: -5);

  /// Si no es 200, contesta esto a todo.
  int status = HttpStatus.ok;

  /// Si quiere que la petición lleve un correo.
  bool wantsEmail = false;

  Uri get address => Uri(scheme: 'http', host: _server.address.address, port: _server.port);

  Future<void> stop() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final body = latin1.decode(await request.fold(<int>[], (all, piece) => all..addAll(piece)));
    final fields = {
      for (final match in RegExp(r'name="(\w+)"\r\nContent-Type: text/plain[^\r]*\r\n\r\n([^\r]*)\r\n').allMatches(body))
        match.group(1)!: match.group(2)!,
    };
    requests.add((request.uri.path, fields));
    if (status != HttpStatus.ok) {
      request.response
        ..statusCode = status
        ..write('{"error":{"name":"InvalidToken","code":"4001","description":"de mentira"}}');
      return request.response.close().then((_) {});
    }
    // El perfil de las teles, que se pide antes: no sirve para nada.
    if (request.uri.path == '/apis/v1/distributors') {
      request.response.write('<device-profile/>');
      return request.response.close().then((_) {});
    }
    final csr = DerNode.parse(decodePem(body, 'CERTIFICATE REQUEST')!).children.first.children;
    if (wantsEmail && csr[1].children.length < 2 && request.uri.path.endsWith('/distributors')) {
      request.response.statusCode = HttpStatus.badRequest;
      return request.response.close().then((_) {});
    }
    final isAuthor = request.uri.path.endsWith('/authors');
    final now = DateTime.now().toUtc();
    final certificate = issueCertificate(
      publicKeyInfo: csr[2].encoded,
      subject: csr[1].encoded,
      issuer: issuers[isAuthor ? 0 : 1].subject,
      issuerKey: _key,
      from: now.add(startsIn),
      until: now.add(const Duration(days: 365)),
      // Las teles que nombra la petición, tal cual.
      extensions: isAuthor
          ? const []
          : [('2.5.29.17', csr[3].children.first.children[1].children.first.children.first.children[1].content)],
    );
    request.response.write(encodePem(certificate.der, 'CERTIFICATE'));
    await request.response.close();
  }
}

/// El lado de la tele del protocolo de `sdbd`.
class _FakeInstaller {
  _FakeInstaller(this.tv, this.socket) {
    socket.listen(_receive, onError: (_) {}, onDone: () {}, cancelOnError: true);
  }

  final FakeTv tv;
  final Socket socket;
  final _unread = <int>[];
  final _accepted = <int, Completer<void>>{};
  final _copies = <int, _FakeCopy>{};
  int _lastId = 100;

  void _send(String command, int first, int second, [List<int> payload = const []]) {
    final number = ByteData.sublistView(ascii.encode(command)).getUint32(0, Endian.little);
    final header = ByteData(24);
    final sum = payload.fold(0, (sum, byte) => sum + byte);
    for (final (index, field) in [number, first, second, payload.length, sum, number ^ 0xffffffff].indexed) {
      header.setUint32(index * 4, field, Endian.little);
    }
    try {
      socket.add([...header.buffer.asUint8List(), ...payload]);
    } on StateError {
      // El móvil ya ha colgado.
    }
  }

  void _receive(Uint8List data) {
    _unread.addAll(data);
    while (_unread.length >= 24) {
      final header = ByteData.sublistView(Uint8List.fromList(_unread.sublist(0, 24)));
      final length = header.getUint32(12, Endian.little);
      if (_unread.length < 24 + length) return;
      final payload = _unread.sublist(24, 24 + length);
      final command = ascii.decode(_unread.sublist(0, 4));
      if (payload.fold(0, (sum, byte) => sum + byte) != header.getUint32(16, Endian.little)) return socket.destroy();
      _unread.removeRange(0, 24 + length);
      _handle(command, header.getUint32(4, Endian.little), header.getUint32(8, Endian.little), payload);
    }
  }

  void _handle(String command, int theirs, int ours, List<int> payload) {
    switch (command) {
      case 'CNXN':
        _send('CNXN', 0x01000000, 256 * 1024, utf8.encode('device::UE43BU8000::0'));
      case 'OPEN':
        final id = ++_lastId;
        _send('OKAY', id, theirs);
        final service = utf8.decode(payload).replaceAll('\x00', '');
        if (service == 'sync:') {
          _copies[id] = _FakeCopy();
        } else {
          unawaited(_serve(id, theirs, service));
        }
      case 'WRTE':
        _send('OKAY', ours, theirs);
        for (final answer in _copies[ours]?.receive(payload, tv) ?? const <List<int>>[]) {
          _send('WRTE', ours, theirs, answer);
        }
      case 'OKAY':
        _accepted.remove(ours)?.complete();
      case 'CLSE':
        _copies.remove(ours);
    }
  }

  Future<void> _serve(int id, int theirs, String service) async {
    final Stream<List<int>> answer;
    if (service == 'capability:') {
      final text = utf8.encode(
        'secure_protocol:disabled\ncpu_arch:armv7\nsdk_toolpath:/home/owner/share/tmp/sdk_tools\nplatform_version:${tv.tizen}\nprofile_name:tv\n',
      );
      answer = Stream.value([text.length & 0xff, text.length >> 8, ...text]);
    } else {
      answer = tv._run(service.replaceFirst('shell:', '')).map(utf8.encode);
    }
    await for (final bytes in answer) {
      for (var at = 0; at < bytes.length; at += 4096) {
        final accepted = _accepted[id] = Completer<void>();
        _send('WRTE', id, theirs, bytes.sublist(at, min(at + 4096, bytes.length)));
        await accepted.future.timeout(const Duration(seconds: 5), onTimeout: () {});
      }
    }
    switch (service.contains('vd_appinstall') ? tv.goodbye : FakeGoodbye.polite) {
      case FakeGoodbye.polite:
        _send('CLSE', id, theirs);
      case FakeGoodbye.never:
        break;
      case FakeGoodbye.abrupt:
        socket.destroy();
    }
  }
}

/// Una copia de un fichero a la tele.
class _FakeCopy {
  final _bytes = <int>[];
  String? _path;
  final _content = BytesBuilder();

  /// Lee lo que llega, y da lo que haya que contestar.
  Iterable<List<int>> receive(List<int> data, FakeTv tv) sync* {
    _bytes.addAll(data);
    while (_bytes.length >= 8) {
      final kind = ascii.decode(_bytes.sublist(0, 4), allowInvalid: true);
      final length = _bytes[4] | _bytes[5] << 8 | _bytes[6] << 16 | _bytes[7] << 24;
      if (kind == 'DONE') {
        // Aquí la longitud es la fecha del fichero, y lo que venga detrás no se lee.
        _bytes.clear();
        tv.files[_path!] = _content.takeBytes();
        yield [...ascii.encode('OKAY'), 0, 0, 0, 0];
        return;
      }
      if (_bytes.length < 8 + length) return;
      final body = _bytes.sublist(8, 8 + length);
      _bytes.removeRange(0, 8 + length);
      switch (kind) {
        case 'SEND':
          _path = utf8.decode(body);
          if (!_path!.startsWith('/home/owner/share/tmp/sdk_tools/')) {
            final refusal = utf8.encode('You cannot push files to this path');
            yield [...ascii.encode('FAIL'), refusal.length, 0, 0, 0, ...refusal];
          }
        case 'DATA':
          _content.add(body);
      }
    }
  }
}
