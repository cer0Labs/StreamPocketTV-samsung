import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'authorities.dart';
import 'x509.dart';

/// Lo que da Samsung al entrar en una cuenta. Vale para pedir los certificados, y no se guarda.
class SamsungLogin {
  const SamsungLogin({required this.token, required this.userId, required this.email});

  final String token;
  final String userId;

  /// Vacío si la cuenta no tiene: entonces Samsung no da el certificado.
  final String email;
}

/// Cómo ha acabado la entrada en Samsung.
sealed class SignInResult {
  const SignInResult();
}

class SignedIn extends SignInResult {
  const SignedIn(this.login);

  final SamsungLogin login;
}

/// Han pulsado «Cancelar» o «Atrás» en la página de Samsung.
class SignInCancelled extends SignInResult {
  const SignInCancelled();
}

/// Samsung ha contestado algo que no se entiende.
class SignInUnreadable extends SignInResult {
  const SignInUnreadable();
}

/// Qué hacer con una dirección a la que quiere ir la página de Samsung.
enum SamsungPlace {
  /// Es parte de la entrada: se queda en la app.
  inside,

  /// Es la entrada con Google, que no puede acabar dentro de una app.
  google,

  /// Es otra web, como el correo: mejor en el navegador, para no perder la página en la que se escribe el código.
  outside,
}

/// Recoge el acceso a Samsung. Su página acaba enviando el resultado a este mismo móvil, como si fuera una web, y aquí se le
/// espera. Es lo que hace la herramienta oficial de Samsung para programadores, y Samsung solo admite esta dirección y este puerto.
class SamsungSignIn {
  SamsungSignIn._(this._language, this._state);

  /// Empieza a esperar. [language] es el de la página, como «es_ES»: con guion normal, Samsung no lo entiende. Falla con una
  /// [SocketException] si otra app tiene ocupado el puerto.
  static Future<SamsungSignIn> start({String language = ''}) async {
    final random = Random.secure();
    final state = base64Url.encode(List.generate(24, (_) => random.nextInt(256)));
    final signIn = SamsungSignIn._(language, state);
    await signIn.reopen();
    return signIn;
  }

  static const _port = 4794;
  static const _path = '/signin/callback';

  /// Los números con los que Android y iOS dicen que no hay IPv6.
  static const _hasNoIpv6 = {97, 99, 47, 49};

  /// Más de lo que ocupa cualquier contestación de Samsung.
  static const _longest = 64 * 1024;

  final String _language;

  /// Un texto distinto cada vez, que Samsung devuelve: sin él, la contestación no es de esta entrada.
  final String _state;
  final _servers = <HttpServer>[];
  final _result = Completer<SignInResult>();

  /// La página de Samsung en la que se entra.
  Uri get page => Uri.https('account.samsung.com', '/accounts/be1dce529476c1a6d407c4c7578c31bd/signInGate', {
    'locale': _language,
    'clientId': 'v285zxnl3h',
    'redirect_uri': 'http://localhost:$_port$_path',
    'state': _state,
    'tokenType': 'TOKEN',
  });

  /// El resultado, en cuanto llegue.
  Future<SignInResult> get result => _result.future;

  /// Si [address] ya es la vuelta a la app.
  static bool isReturn(Uri address) => address.scheme == 'http' && address.host == 'localhost' && address.port == _port;

  /// Qué hacer con [address].
  static SamsungPlace placeOf(Uri address) {
    if (address.scheme == 'about' || isReturn(address)) return SamsungPlace.inside;
    final host = address.host.toLowerCase();
    // Al buzón de Gmail se va pasando por la misma página, pero para leer el código que manda Samsung.
    if (host == 'accounts.google.com') return address.queryParameters['service'] == 'mail' ? SamsungPlace.outside : SamsungPlace.google;
    final isSamsung = address.scheme == 'https' && (host == 'samsung.com' || host.endsWith('.samsung.com'));
    return isSamsung ? SamsungPlace.inside : SamsungPlace.outside;
  }

  /// Vuelve a escuchar. Hace falta al regresar a la app: mientras se lee el código de un SMS, el móvil puede haber cerrado el puerto.
  Future<void> reopen() async {
    if (_result.isCompleted) return;
    await stop();
    // Solo se puede entrar desde este móvil. «localhost» puede ser cualquiera de las dos direcciones.
    _listen(await HttpServer.bind(InternetAddress.loopbackIPv4, _port));
    try {
      _listen(await HttpServer.bind(InternetAddress.loopbackIPv6, _port, v6Only: true));
    } on SocketException catch (error) {
      // Hay móviles sin IPv6. Pero si lo que pasa es que el puerto lo tiene otra app, el acceso le llegaría a ella.
      if (_hasNoIpv6.contains(error.osError?.errorCode)) return;
      await stop();
      rethrow;
    }
  }

  /// Deja de escuchar.
  Future<void> stop() async {
    final servers = List.of(_servers);
    _servers.clear();
    await Future.wait(servers.map((server) => server.close(force: true)));
  }

  void _listen(HttpServer server) {
    _servers.add(server);
    server.listen((request) => unawaited(_answer(request).catchError((_) {})), onError: (_) {});
  }

  Future<void> _answer(HttpRequest request) async {
    final (status, result) = await _read(request);
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.html
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..write('<!doctype html><meta charset="utf-8">');
    try {
      await request.response.close();
    } finally {
      if (result != null && !_result.isCompleted) _result.complete(result);
    }
  }

  Future<(int, SignInResult?)> _read(HttpRequest request) async {
    // El navegador pide también el icono de la página.
    if (request.uri.path != _path) return (HttpStatus.notFound, null);
    final fields = {...request.uri.queryParameters};
    if (request.method == 'POST') {
      final body = BytesBuilder(copy: false);
      await for (final piece in request.timeout(const Duration(seconds: 15))) {
        body.add(piece);
        if (body.length > _longest) return (HttpStatus.requestEntityTooLarge, null);
      }
      try {
        fields.addAll(Uri.splitQueryString(utf8.decode(body.takeBytes(), allowMalformed: true)));
      } on ArgumentError {
        // Es como avisa Dart de un «%» suelto.
        return (HttpStatus.badRequest, null);
      }
    }
    if (fields['state'] != _state) return (HttpStatus.badRequest, null);
    // Al cancelar, Samsung vuelve a la misma dirección, sin código.
    final code = fields['code'] ?? '';
    return (HttpStatus.ok, code.isEmpty ? const SignInCancelled() : _readLogin(code));
  }

  static SignInResult _readLogin(String code) {
    try {
      if (jsonDecode(code) case final Map<String, Object?> json) {
        String text(String name) => '${json[name] ?? ''}'.trim();
        final login = SamsungLogin(token: text('access_token'), userId: text('userId'), email: text('inputEmailID'));
        if (login.token.isNotEmpty && login.userId.isNotEmpty) return SignedIn(login);
      }
    } on FormatException {
      // No se registra: podría llevar el acceso.
    }
    return const SignInUnreadable();
  }
}

/// Por qué Samsung no da un certificado.
enum SamsungProblem {
  /// No contesta: suele ser que el móvil no tiene internet.
  unreachable,

  /// Contesta, pero está averiado, o ha cambiado algo. Le pasa de vez en cuando, y no es culpa de la cuenta.
  down,

  /// Se le ha pedido demasiadas veces seguidas.
  tooMany,

  /// No admite esa cuenta.
  refused,
}

/// Un fallo pidiéndole un certificado a Samsung. [detail] es para el registro.
class SamsungException implements Exception {
  const SamsungException(this.problem, [this.detail = '']);

  final SamsungProblem problem;
  final String detail;

  @override
  String toString() => 'SamsungException(${problem.name}: $detail)';
}

/// El servicio de Samsung que da certificados para instalar apps propias. Cada uno viene con el de quien lo emite detrás, que es
/// como hay que ponerlos en la firma.
class SamsungCertificates {
  SamsungCertificates({Uri? server, List<Certificate>? issuers, this.retryPause = const Duration(seconds: 2)})
    : _server = server ?? Uri.https('svdca.samsungqbe.com'),
      _issuers = issuers ?? [samsungAuthorCa, samsungDistributorCa];

  /// Lo que se espera antes de insistir.
  final Duration retryPause;
  final Uri _server;
  final List<Certificate> _issuers;

  /// El certificado que dice quién firma la app.
  Future<List<Certificate>> author(Uint8List request, SamsungLogin login) =>
      _ask('/apis/v3/authors', {'access_token': login.token, 'user_id': login.userId, 'platform': 'VD'}, request, 'author.csr');

  /// El que dice en qué teles se puede instalar. Primero hay que pedir el perfil de las teles y después el certificado: así lo hacen
  /// el código de Samsung y las herramientas que llevan años funcionando. El perfil no se usa para nada.
  Future<List<Certificate>> distributor(Uint8List request, SamsungLogin login) async {
    final fields = {
      'access_token': login.token,
      'user_id': login.userId,
      'privilege_level': 'public',
      'developer_type': 'Individual',
      'platform': 'VD',
    };
    try {
      await _post('/apis/v1/distributors', fields, request, 'distributor.csr');
    } on SamsungException catch (error) {
      // Esa contestación no se usa: si falla porque Samsung la ha quitado, puede que lo otro siga yendo.
      if (error.problem != SamsungProblem.refused && error.problem != SamsungProblem.down) rethrow;
    }
    return _ask('/apis/v3/distributors', fields, request, 'distributor.csr');
  }

  /// Pide un certificado, y le pone detrás el de quien lo emite.
  Future<List<Certificate>> _ask(String path, Map<String, String> fields, Uint8List request, String fileName) async {
    final Certificate certificate;
    try {
      certificate = Certificate.parse(await _post(path, fields, request, fileName));
    } on FormatException {
      throw const SamsungException(SamsungProblem.down, 'no es un certificado');
    } on RangeError {
      throw const SamsungException(SamsungProblem.down, 'es un certificado a medias');
    }
    final issuer = _issuers.where(certificate.isIssuedBy).firstOrNull;
    if (issuer == null) throw const SamsungException(SamsungProblem.down, 'lo ha emitido alguien desconocido');
    return [certificate, issuer];
  }

  /// Envía una petición. Si Samsung falla por su lado, insiste.
  Future<Uint8List> _post(String path, Map<String, String> fields, Uint8List request, String fileName) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await _postOnce(path, fields, request, fileName);
      } on SamsungException catch (error) {
        if (error.problem != SamsungProblem.down || attempt == 3) rethrow;
        await Future<void>.delayed(retryPause * attempt);
      }
    }
  }

  Future<Uint8List> _postOnce(String path, Map<String, String> fields, Uint8List request, String fileName) async {
    const patience = Duration(seconds: 30);
    final boundary = 'streampockettv${Random.secure().nextInt(1 << 32)}${Random.secure().nextInt(1 << 32)}';
    final body = BytesBuilder(copy: false);
    void write(String text) => body.add(utf8.encode(text));
    fields.forEach((name, value) {
      write('--$boundary\r\nContent-Disposition: form-data; name="$name"\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n$value\r\n');
    });
    write(
      '--$boundary\r\nContent-Disposition: form-data; name="csr"; filename="$fileName"\r\nContent-Type: application/octet-stream\r\n\r\n',
    );
    body.add(request);
    write('\r\n--$boundary--\r\n');

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final post = await client.postUrl(_server.replace(path: path)).timeout(patience);
      post.headers.contentType = ContentType('multipart', 'form-data', parameters: {'boundary': boundary});
      post
        ..contentLength = body.length
        ..add(body.takeBytes());
      final response = await post.close().timeout(patience);
      final answer = BytesBuilder(copy: false);
      await response.forEach(answer.add).timeout(patience);
      final bytes = answer.takeBytes();
      if (response.statusCode == HttpStatus.forbidden) throw const SamsungException(SamsungProblem.tooMany, '403');
      if (response.statusCode != HttpStatus.ok) {
        final isRefusal = response.statusCode == HttpStatus.badRequest || response.statusCode == HttpStatus.unauthorized;
        throw SamsungException(isRefusal ? SamsungProblem.refused : SamsungProblem.down, '${response.statusCode} ${_reason(bytes)}');
      }
      return bytes;
    } on TimeoutException {
      throw const SamsungException(SamsungProblem.unreachable, 'sin respuesta');
    } on IOException catch (error) {
      throw SamsungException(SamsungProblem.unreachable, '${error.runtimeType}');
    } on OSError catch (error) {
      throw SamsungException(SamsungProblem.unreachable, '${error.errorCode}');
    } finally {
      client.close(force: true);
    }
  }

  /// Lo que dice Samsung de un error: su nombre y su código, sin nada del usuario.
  static String _reason(Uint8List bytes) {
    try {
      if (jsonDecode(utf8.decode(bytes)) case {'error': final Map<String, Object?> error}) {
        return [error['name'], error['code']].nonNulls.join(' ');
      }
    } on FormatException {
      // No siempre es JSON.
    }
    return '';
  }
}
