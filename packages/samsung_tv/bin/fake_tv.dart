/// Enciende en este PC una tele Samsung de mentira, para ver la app entera sin una de verdad:
///
///     dart run samsung_tv:fake_tv [--tizen 6.5] [--name "Tele del salón"] [--phone 10.0.2.15] [--address 0.0.0.0]
///
/// Con Tizen 7.0 o posterior, la app pide una cuenta de Samsung de verdad, y la tele no admite lo que se firme con ella.
///
/// Un emulador de Android la encuentra solo, en 10.0.2.2. `--phone` es la dirección que tiene el emulador dentro de su red.
/// Con `--address 0.0.0.0` la ve toda la red de casa; si no, solo este PC. Se maneja desde el navegador, en
/// http://localhost:8099.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';

const _controlPort = 8099;
const _restartTime = Duration(seconds: 12);

Future<void> main(List<String> arguments) async {
  String option(String name, String other) {
    final at = arguments.indexOf('--$name');
    return at < 0 || at + 1 >= arguments.length ? other : arguments[at + 1];
  }

  final tizen = option('tizen', '6.5');
  final year = switch (double.parse(tizen)) {
    < 6.5 => 2021,
    < 7 => 2022,
    < 8 => 2023,
    < 9 => 2024,
    _ => 2025,
  };
  var phone = option('phone', '');
  final address = InternetAddress(option('address', InternetAddress.loopbackIPv4.address));
  final tv = await FakeTv.start(
    name: option('name', 'Tele del salón'),
    tizen: tizen,
    year: year,
    address: address,
    infoPort: infoPort,
    installPort: installPort,
    remotePort: remotePort,
  );
  tv
    ..stepTime = const Duration(milliseconds: 900)
    ..seenAs = (address) => phone.isNotEmpty && address == InternetAddress.loopbackIPv4.address ? phone : address;

  final control = await HttpServer.bind(InternetAddress.loopbackIPv4, _controlPort);
  stdout.writeln('Tele de $year (Tizen $tizen) encendida. Para manejarla: http://localhost:$_controlPort');
  await for (final request in control) {
    final query = request.uri.queryParameters;
    bool? yesOrNo() => switch (query['value']) {
      'yes' => true,
      'no' => false,
      _ => null,
    };
    switch (request.uri.path) {
      case '/phone':
        phone = query['address'] ?? '';
      case '/write':
        tv.writeAddress(query['host'] ?? '');
      case '/restart':
        unawaited(tv.restart(time: Duration(seconds: int.tryParse(query['seconds'] ?? '') ?? _restartTime.inSeconds)));
      case '/press':
        // Lo que haría alguien con el mando de verdad: /press?keys=HOME,RIGHT
        (query['keys'] ?? '').split(',').map((key) => 'KEY_$key').forEach(tv.menu.press);
      case '/off':
        tv.switchOff();
      case '/on':
        tv.switchOn();
      case '/online':
        tv.isOnline = yesOrNo() ?? true;
      case '/remote':
        tv.allowsRemote = yesOrNo();
      case '/internet':
        tv.hasInternet = yesOrNo() ?? true;
      case '/space':
        tv.hasSpace = yesOrNo() ?? true;
      case '/clock':
        final days = int.tryParse(query['days'] ?? '') ?? 0;
        tv.clock = () => DateTime.now().add(Duration(days: days));
      case '/old-copy':
        // Una copia que instaló otro móvil.
        tv.apps[query['id'] ?? ''] = FakeApp(version: query['version'] ?? '0.0.1', author: utf8.encode('otro'));
    }
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      const JsonEncoder.withIndent('  ').convert({
        'developer': tv.isDeveloperOn,
        'address': tv.developerHost,
        'online': tv.isOnline,
        'awake': tv.isAwake,
        'screen': '${tv.menu.place.name}, ${tv.menu.focus}, ${tv.menu.isOn ? 'On' : 'Off'}, ${tv.menu.boxes.join('.')}',
        'keys': tv.keys.length,
        'apps': {for (final MapEntry(:key, :value) in tv.apps.entries) key: value.version},
        'launched': tv.launched,
        'orders': [
          '/phone?address=10.0.2.16',
          '/write?host=192.168.1.34',
          '/press?keys=HOME,RIGHT,DOWN,ENTER,1,2,3,4,5',
          '/restart?seconds=12',
          '/off',
          '/on',
          '/online?value=no',
          '/remote?value=yes|no|nobody',
          '/internet?value=no',
          '/space?value=no',
          '/clock?days=-3',
          '/old-copy?id=StrmPocket.StreamPocketTV',
        ],
      }),
    );
    await request.response.close();
  }
}
