import 'dart:convert';
import 'dart:typed_data';

import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:samsung_tv/src/der.dart';
import 'package:test/test.dart';

import 'support.dart';

const _tv = '2DCKJITTLDPSA';

void main() {
  test('se guarda y se lee entera', () async {
    final samsung = await startSamsung();
    final wallet = Wallet(key: testKey);
    await wallet.renew(_tv, login, SamsungCertificates(server: samsung.address, issuers: samsung.issuers), DateTime.now());
    final json = jsonEncode(wallet.toJson());
    final read = Wallet.fromJson(jsonDecode(json) as Map<String, Object?>);
    expect(jsonEncode(read.toJson()), json);
    expect(read.profileFor(_tv, DateTime.now()), isNotNull);
  });

  test('una estropeada no se lee a medias', () {
    expect(() => Wallet.fromJson({'key': 'AAAA'}), throwsA(anything));
    expect(() => Wallet.fromJson({}), throwsA(anything));
  });

  test('guarda la clave tal cual', () {
    final der = testKey.toDer();
    expect(sameBytes(RsaKey.fromDer(der).toDer(), der), isTrue);
    expect(RsaKey.fromDer(der).signSha256(Uint8List(3)), testKey.signSha256(Uint8List(3)));
  });

  group('los certificados de Samsung', () {
    late Wallet wallet;
    late SamsungCertificates certificates;
    late List<(String, Map<String, String>)> requests;
    late FakeSamsung samsung;

    setUp(() async {
      samsung = await startSamsung();
      wallet = Wallet(key: testKey);
      certificates = SamsungCertificates(server: samsung.address, issuers: samsung.issuers);
      requests = samsung.requests;
    });

    int asked(String path) => requests.where((request) => request.$1.endsWith(path)).length;

    test('sirven para la tele para la que se pidieron, mientras valgan', () async {
      final now = DateTime.now();
      expect(wallet.profileFor(_tv, now), isNull);
      await wallet.renew(_tv, login, certificates, now);
      expect(wallet.profileFor(_tv, now), isNotNull);
      expect(wallet.profileFor(_tv.toLowerCase(), now), isNotNull);
      expect(wallet.profileFor('OTRATELE12345', now), isNull);
      expect(wallet.profileFor(_tv, now.add(const Duration(days: 400))), isNull);
    });

    test('se piden en el orden en el que los pide Samsung', () async {
      await wallet.renew(_tv, login, certificates, DateTime.now());
      expect(requests.map((request) => request.$1), ['/apis/v3/authors', '/apis/v1/distributors', '/apis/v3/distributors']);
    });

    test('al caducar se renuevan los dos, con la misma clave', () async {
      await wallet.renew(_tv, login, certificates, DateTime.now());
      final author = wallet.author!.first;
      // Los de mentira valen siempre un año desde hoy, así que «dentro de 400 días» no llegan a valer: basta con ver qué se pide.
      await wallet.renew(_tv, login, certificates, DateTime.now().add(const Duration(days: 400))).then((_) {}, onError: (_) {});
      expect(asked('/authors'), 2);
      expect(wallet.author!.first.publicKeyInfo, author.publicKeyInfo);
    });

    test('con otra tele, el de autor sigue igual y el de distribuidor vale para las dos', () async {
      await wallet.renew(_tv, login, certificates, DateTime.now());
      final author = wallet.author!.first.der;
      await wallet.renew('OTRATELE12345', login, certificates, DateTime.now());
      expect(wallet.author!.first.der, author);
      expect(wallet.distributor!.first.devices, {'OTRATELE12345', _tv});
      expect(asked('/authors'), 1);
    });

    test('caben veinte teles: con otra más, se cae la que menos se usa', () async {
      for (var i = 0; i < 21; i++) {
        await wallet.renew('TELE${i.toString().padLeft(8, '0')}', login, certificates, DateTime.now());
      }
      final devices = wallet.distributor!.first.devices;
      expect(devices.length, 20);
      expect(devices.first, 'TELE00000020');
      expect(devices, isNot(contains('TELE00000000')));
    });

    test('se piden sin el correo de nadie, y con él solo si Samsung lo exige', () async {
      const noEmail = SamsungLogin(token: 'x', userId: 'x', email: '');
      await wallet.renew(_tv, noEmail, certificates, DateTime.now());
      expect(asked('/v3/distributors'), 1);
      samsung.wantsEmail = true;
      await wallet.renew(_tv, login, certificates, DateTime.now());
      expect(asked('/v3/distributors'), 3);
      expect(wallet.profileFor(_tv, DateTime.now()), isNotNull);
      await expectLater(wallet.renew(_tv, noEmail, certificates, DateTime.now()), samsungFailsWith(SamsungProblem.refused));
    });
  });
}
