import 'dart:io';

import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:test/test.dart';

void main() {
  group('las direcciones que se prueban', () {
    test('empiezan por las de al lado y no se dejan ninguna', () {
      final neighbours = const LocalNetwork('192.168.1.34').neighbours.toList();
      expect(neighbours.take(4), ['192.168.1.35', '192.168.1.33', '192.168.1.36', '192.168.1.32']);
      expect(neighbours.length, 253);
      expect(neighbours.toSet().length, 253);
      expect(neighbours, isNot(contains('192.168.1.34')));
      expect(neighbours, isNot(contains('192.168.1.0')));
      expect(neighbours, isNot(contains('192.168.1.255')));
    });

    test('en una red de malla llegan a las cuatro partes', () {
      final neighbours = const LocalNetwork('192.168.5.10', prefix: 22).neighbours.toSet();
      expect(neighbours.length, 1021);
      expect(neighbours, containsAll(['192.168.4.1', '192.168.5.255', '192.168.6.0', '192.168.7.254']));
    });

    test('en una enorme se queda con las 1021 más cercanas', () {
      final neighbours = const LocalNetwork('10.0.5.10', prefix: 8).neighbours.toSet();
      expect(neighbours.length, 1021);
      expect(neighbours, containsAll(['10.0.4.1', '10.0.7.254']));
    });
  });

  test('encuentra las teles Samsung y no se confunde con lo demás', () async {
    final tv = await FakeTv.start(address: InternetAddress('127.0.0.9'));
    addTearDown(tv.stop);
    final router = await HttpServer.bind('127.0.0.5', tv.infoPort);
    addTearDown(() => router.close(force: true));
    router.listen((request) {
      request.response.write('<html>Router</html>');
      request.response.close().ignore();
    });

    final found = await findTvs([const LocalNetwork('127.0.0.1', prefix: 28)], port: tv.infoPort).toList();
    expect(found.map((tv) => tv.host), ['127.0.0.9']);
  });

  test('se puede dejar a medias', () async {
    final tv = await FakeTv.start(address: InternetAddress('127.0.0.9'));
    addTearDown(tv.stop);
    final first = await findTvs([const LocalNetwork('127.0.0.1', prefix: 28)], port: tv.infoPort).first;
    expect(first.host, '127.0.0.9');
  });

  test('sabe si una dirección es de su red', () {
    const home = LocalNetwork('192.168.5.10', prefix: 22);
    for (final host in ['192.168.4.1', '192.168.7.254']) {
      expect(home.contains(host), isTrue, reason: host);
    }
    for (final host in ['192.168.8.1', '10.0.0.1', '', 'tele', 'fe80::1']) {
      expect(home.contains(host), isFalse, reason: host);
    }
  });
}
