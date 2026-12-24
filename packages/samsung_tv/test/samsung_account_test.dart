import 'dart:convert';
import 'dart:io';

import 'package:samsung_tv/samsung_tv.dart';
import 'package:samsung_tv/src/x509.dart';
import 'package:test/test.dart';

import 'support.dart';

/// La app como la ve la página de Samsung: envía [form] a la dirección que se le dio.
Future<int> _return(SamsungSignIn signIn, Map<String, String>? form, {String query = '', String? state}) async {
  final page = signIn.page.queryParameters;
  final target = Uri.parse('${page['redirect_uri']}$query');
  final client = HttpClient();
  try {
    if (form == null) return (await (await client.getUrl(target)).close()).statusCode;
    final post = await client.postUrl(target);
    post.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    post.write(Uri(queryParameters: {'state': state ?? page['state']!, ...form}).query);
    return (await post.close()).statusCode;
  } finally {
    client.close(force: true);
  }
}

const _code = {'access_token': 'pase', 'userId': 'usuario', 'inputEmailID': 'ana+tele@example.com'};

void main() {
  group('entrar en la cuenta', () {
    late SamsungSignIn signIn;

    setUp(() async => signIn = await SamsungSignIn.start(language: 'es_ES'));
    tearDown(() => signIn.stop());

    Future<SignInResult> result() => signIn.result.timeout(const Duration(seconds: 2));

    test('abre la página de Samsung en el idioma del móvil, con un texto secreto distinto cada vez', () async {
      expect(signIn.page.host, 'account.samsung.com');
      expect(signIn.page.queryParameters, containsPair('locale', 'es_ES'));
      // Samsung solo admite esta, letra por letra.
      expect(signIn.page.queryParameters['redirect_uri'], 'http://localhost:4794/signin/callback');
      final state = signIn.page.queryParameters['state']!;
      await signIn.stop();
      signIn = await SamsungSignIn.start();
      expect(state.length, greaterThan(20));
      expect(signIn.page.queryParameters['state'], isNot(state));
    });

    test('recoge el acceso, también si el correo lleva un «+»', () async {
      expect(await _return(signIn, {'code': jsonEncode(_code)}), HttpStatus.ok);
      final login = (await result() as SignedIn).login;
      expect((login.token, login.userId, login.email), ('pase', 'usuario', 'ana+tele@example.com'));
    });

    test('deja pasar una cuenta sin correo: de eso avisa la app', () async {
      await _return(signIn, {
        'code': jsonEncode({..._code, 'inputEmailID': null}),
      });
      expect((await result() as SignedIn).login.email, isEmpty);
    });

    test('al cancelar, lo dice', () async {
      expect(await _return(signIn, null, query: '?state=${signIn.page.queryParameters['state']}'), HttpStatus.ok);
      expect(await result(), isA<SignInCancelled>());
    });

    test('dice si la contestación no se entiende', () async {
      await _return(signIn, {'code': '{"error":"x"}'});
      expect(await result(), isA<SignInUnreadable>());
    });

    test('no se cree una contestación que no es de esta entrada, y sigue esperando', () async {
      expect(await _return(signIn, {'code': jsonEncode(_code)}, state: 'otro'), HttpStatus.badRequest);
      // Una enorme se corta sin leerla entera: quien la envía puede ver el error o la conexión cerrada.
      await _return(signIn, {'code': 'x' * 100000}).then((status) => expect(status, HttpStatus.requestEntityTooLarge), onError: (_) {});
      expect(await _return(signIn, null, query: '/../favicon.ico'), HttpStatus.notFound);
      await _return(signIn, {'code': jsonEncode(_code)});
      expect(await result(), isA<SignedIn>());
    });

    test('al volver a la app escucha otra vez, y la contestación sigue valiendo', () async {
      await signIn.reopen();
      await _return(signIn, {'code': jsonEncode(_code)});
      expect(await result(), isA<SignedIn>());
    });
  });

  test('si otra app tiene ocupado el puerto, también por IPv6, no se abre la página: el acceso le llegaría a ella', () async {
    for (final address in [InternetAddress.loopbackIPv4, InternetAddress.loopbackIPv6]) {
      final other = await ServerSocket.bind(address, 4794, v6Only: address.type == InternetAddressType.IPv6);
      await expectLater(SamsungSignIn.start(), throwsA(isA<SocketException>()));
      await other.close();
    }
  });

  test('sabe qué páginas se quedan en la app', () {
    SamsungPlace place(String address) => SamsungSignIn.placeOf(Uri.parse(address));
    for (final address in [
      'https://account.samsung.com/x',
      'https://samsung.com/',
      'http://localhost:4794/signin/callback',
      'about:blank',
    ]) {
      expect(place(address), SamsungPlace.inside, reason: address);
    }
    expect(place('https://accounts.google.com/o/oauth2/v2/auth?x=1'), SamsungPlace.google);
    const inbox = 'https://accounts.google.com/v3/signin/identifier?continue=https%3A%2F%2Fmail.google.com%2Fmail%2F&service=mail';
    for (final address in [
      inbox,
      'https://mail.google.com/',
      'https://notsamsung.com/',
      'http://account.samsung.com/',
      'http://localhost:80/',
      'intent://x',
    ]) {
      expect(place(address), SamsungPlace.outside, reason: address);
    }
  });

  group('pedir certificados', () {
    test('envía lo mismo que la herramienta oficial', () async {
      final samsung = await startSamsung();
      final certificates = SamsungCertificates(server: samsung.address, issuers: samsung.issuers);
      final request = utf8.encode(
        '-----BEGIN CERTIFICATE REQUEST-----\n${base64.encode(authorRequest(testKey, 'x'))}\n-----END CERTIFICATE REQUEST-----',
      );
      final chain = await certificates.author(request, login);
      expect(chain.length, 2);
      expect(samsung.requests.single.$1, '/apis/v3/authors');
      expect(samsung.requests.single.$2, {'access_token': 'pase', 'user_id': 'usuario', 'platform': 'VD'});
    });

    test('dice por qué no los da', () async {
      final samsung = await startSamsung();
      final certificates = SamsungCertificates(server: samsung.address, issuers: samsung.issuers, retryPause: Duration.zero);
      Future<Object> ask() => certificates.author(utf8.encode('x'), login);
      samsung.status = HttpStatus.forbidden;
      await expectLater(ask(), samsungFailsWith(SamsungProblem.tooMany));
      expect(samsung.requests.length, 1);
      // Si el que falla es Samsung, se insiste.
      samsung.status = HttpStatus.badGateway;
      await expectLater(ask(), samsungFailsWith(SamsungProblem.down));
      expect(samsung.requests.length, 4);
      samsung.status = HttpStatus.unauthorized;
      await expectLater(ask(), samsungFailsWith(SamsungProblem.refused));
      await samsung.stop();
      await expectLater(ask(), samsungFailsWith(SamsungProblem.unreachable));
    });

    test('no acepta los que emite otro', () async {
      final samsung = await startSamsung();
      final certificates = SamsungCertificates(server: samsung.address);
      await expectLater(
        Wallet(key: testKey).renew('2DCKJITTLDPSA', login, certificates, DateTime.now()),
        samsungFailsWith(SamsungProblem.down),
      );
    });
  });
}
