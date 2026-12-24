import 'dart:convert';

import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:test/test.dart';

const _noPause = Duration.zero;

void main() {
  late FakeTv tv;

  setUp(() async => tv = await FakeTv.start(remotePort: 0));
  tearDown(() => tv.stop());

  TvRemote remote({String pass = ''}) {
    final remote = TvRemote('127.0.0.1', pass: pass, port: tv.remotePort!);
    addTearDown(remote.close);
    return remote;
  }

  test('si lo permiten en la tele, le llegan las teclas y da un pase', () async {
    final phone = remote();
    expect(await phone.connect(), RemoteAnswer.accepted);
    expect(phone.pass, isNotEmpty);
    expect(await phone.press([RemoteKey.home, ...RemoteKey.digits('102')], pause: _noPause), isTrue);
    expect(await phone.press([RemoteKey.enter], pause: _noPause, isHeld: true), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(tv.keys, ['KEY_HOME', 'KEY_1', 'KEY_0', 'KEY_2', 'Press KEY_ENTER', 'Release KEY_ENTER']);
  });

  test('con el pase no vuelve a preguntar', () async {
    final phone = remote();
    await phone.connect();
    // Ya no hay nadie delante de la tele para contestar.
    tv.allowsRemote = null;
    expect(await remote(pass: phone.pass).connect(patience: const Duration(seconds: 2)), RemoteAnswer.accepted);
  });

  test('si el pase ya no vale, vuelve a pedir permiso', () async {
    tv.forgetsPass = true;
    final phone = remote(pass: '111');
    expect(await phone.connect(), RemoteAnswer.accepted);
    expect(phone.pass, isNot('111'));
  });

  test('el nombre no lleva nada que haya que escapar', () {
    expect(base64.encode(utf8.encode(TvRemote.name)), isNot(contains('=')));
  });

  test('si dicen que no, lo dice', () async {
    tv.allowsRemote = false;
    final phone = remote();
    expect(await phone.connect(), RemoteAnswer.denied);
    expect(await phone.press([RemoteKey.home]), isFalse);
  });

  test('si nadie contesta, deja de esperar', () async {
    tv.allowsRemote = null;
    expect(await remote().connect(patience: const Duration(milliseconds: 200)), RemoteAnswer.ignored);
  });

  test('sin tele, no está disponible', () async {
    final port = tv.remotePort!;
    await tv.stop();
    expect(await TvRemote('127.0.0.1', port: port).connect(), RemoteAnswer.unavailable);
  });

  test('si se corta, la siguiente tecla lo dice', () async {
    final phone = remote();
    await phone.connect();
    await tv.stop();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(await phone.press([RemoteKey.home], pause: _noPause), isFalse);
  });

  test('si el móvil ha estado en otra app y se ha cortado, vuelve a entrar con el pase', () async {
    final phone = remote();
    await phone.connect();
    await tv.restart();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(phone.isConnected, isFalse);
    tv.allowsRemote = null;
    expect(await phone.press([RemoteKey.home], pause: _noPause), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(tv.keys, ['KEY_HOME']);
  });

  test('si la tele rechaza las teclas, deja de hacer de mando', () async {
    tv.rejectsKeys = true;
    final phone = remote();
    expect(await phone.connect(), RemoteAnswer.accepted);
    await phone.press([RemoteKey.home], pause: const Duration(milliseconds: 100));
    expect((phone.isConnected, phone.pass), (false, ''));
  });

  test('llega solo hasta los ajustes de las apps y rellena la ventana', () async {
    final phone = remote();
    await phone.connect();
    Future<void> press(List<String> keys) async {
      expect(await phone.press(keys, pause: _noPause), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }

    await press([RemoteKey.home, RemoteKey.right, RemoteKey.right, ...List.filled(25, RemoteKey.down), RemoteKey.up]);
    expect(tv.menu.isSettingsLit, isTrue);
    await press([RemoteKey.enter, ...RemoteKey.digits('12345')]);
    expect(tv.menu.place, FakePlace.window);
    await press([RemoteKey.enter, RemoteKey.down]);
    expect(tv.menu.focus, '2');
    await press([RemoteKey.left, RemoteKey.left]);
    for (final part in ['192', '168', '1', '34']) {
      await press([...RemoteKey.digits(part), RemoteKey.right]);
    }
    await press([RemoteKey.down, RemoteKey.left]);
    expect((tv.menu.focus, tv.menu.isOn, tv.menu.boxes.join('.')), ('ok', true, '192.168.1.34'));
    await press([RemoteKey.enter]);
    expect((tv.isDeveloperOn, tv.developerHost), (true, '192.168.1.34'));
  });
}
