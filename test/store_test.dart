import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/store.dart';

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('instalador'));
  tearDown(() => folder.deleteSync(recursive: true));

  const tv = KnownTv(id: 'uuid:1', host: '192.168.1.40', name: 'Salón');

  test('recuerda las teles, con la última la primera', () async {
    final store = await Store.open(folder);
    await store.rememberTv(tv);
    await store.rememberTv(const KnownTv(id: 'uuid:2', host: '192.168.1.41', name: 'Cocina'));
    await store.rememberTv(tv.copyWith(host: '192.168.1.50', version: '0.1.0'));

    final again = await Store.open(folder);
    expect(again.tvs.map((tv) => (tv.name, tv.host, tv.version)), [('Salón', '192.168.1.50', '0.1.0'), ('Cocina', '192.168.1.41', '')]);
    expect(again.tv('uuid:2')?.name, 'Cocina');
    expect(again.tv('uuid:3'), isNull);
  });

  test('con el fichero estropeado empieza de cero en vez de fallar', () async {
    File('${folder.path}/tvs.json').writeAsStringSync('{"tvs":[{"id":1}, "x"');
    expect((await Store.open(folder)).tvs, isEmpty);
    File('${folder.path}/tvs.json').writeAsStringSync('{"tvs":[{"id":1}, "x"]}');
    expect((await Store.open(folder)).tvs, isEmpty);
  });

  test('la clave con la que se firma es siempre la misma', () async {
    final first = await (await Store.open(folder)).wallet();
    final again = await (await Store.open(folder)).wallet();
    expect(again.key.toDer(), first.key.toDer());
  });

  test('una clave estropeada se aparta, no se borra', () async {
    File('${folder.path}/wallet.json').writeAsStringSync('{"key":"AAAA"}');
    await (await Store.open(folder)).wallet();
    expect(File('${folder.path}/wallet.json.bad').existsSync(), isTrue);
    expect(File('${folder.path}/wallet.json').readAsStringSync(), contains('"key":"MII'));
  });
}
