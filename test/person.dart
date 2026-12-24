import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:samsung_tv/src/zip.dart';
import 'package:streampockettv_installer/src/guide.dart';
import 'package:streampockettv_installer/src/phone.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/store.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

/// Los tiempos de los tests. [permission] es lo que se espera a que valga un certificado de Samsung.
Pace fastPace({Duration permission = const Duration(milliseconds: 60), Duration awake = const Duration(minutes: 1)}) => Pace(
  awake: awake,
  look: const Duration(milliseconds: 25),
  call: const Duration(milliseconds: 150),
  moreTvs: const Duration(milliseconds: 20),
  search: const Duration(milliseconds: 2500),
  beforeNotice: const Duration(milliseconds: 5),
  notice: const Duration(milliseconds: 400),
  page: const Duration(milliseconds: 30),
  key: const Duration(milliseconds: 1),
  check: const Duration(milliseconds: 400),
  black: const Duration(milliseconds: 3000),
  closed: const Duration(milliseconds: 1500),
  busy: const Duration(milliseconds: 600),
  unplugged: const Duration(milliseconds: 50),
  permission: permission,
  again: const Duration(milliseconds: 10),
);

/// Dónde está la tele de mentira, y cómo ve al móvil.
const tvHost = '127.0.0.2';
const phoneHost = '127.0.0.1';

/// Quien hace la app, que la firma en su PC para las teles de 2022.
final _sdk = FakeSdk();
final _homeKey = RsaKey.generate();

/// StreamPocketTV, sin nada dentro. Firmada, salvo que se diga lo contrario.
Uint8List tvPackage(String version, {String id = TvAppSource.appId, bool isSigned = true, RsaKey? key}) {
  final package = _package(version, id);
  return isSigned ? signPackage(package, _sdk.profile(key ?? _homeKey)) : package;
}

Uint8List _package(String version, String id) => zip([
  (
    name: 'config.xml',
    content: Uint8List.fromList(
      '<widget version="$version" id="x"><tizen:application id="$id" package="${id.split('.').first}" required_version="6.5"/></widget>'
          .codeUnits,
    ),
  ),
  (name: 'index.html', content: Uint8List.fromList('<title>x</title>'.codeUnits)),
]);

/// Los ficheros que lleva dentro el instalador.
class FakeBundle extends CachingAssetBundle {
  FakeBundle(this.package);

  final Uint8List? package;

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(package ?? (throw FlutterError('No está $key')));
}

/// Un móvil de mentira.
class FakePhone implements Phone {
  FakePhone(this._folder);

  final Directory _folder;
  bool hasWifi = true;
  bool hasVpn = false;
  bool isAllowed = true;
  @override
  bool isIPhone = false;
  String? address = phoneHost;
  bool isAwake = false;

  /// Un fallo que no se espera, al preguntarle por su conexión.
  Object? failure;
  final opened = <String>[];
  final spoken = <String>[];
  bool hasVoice = true;

  @override
  Future<PhoneConnection> connection() async => failure != null
      ? throw failure!
      : PhoneConnection(hasVpn: hasVpn, isAllowed: isAllowed, networks: [if (hasWifi) const LocalNetwork(phoneHost, prefix: 30)]);

  @override
  Future<String?> addressFor(String tv) async => hasWifi ? address : null;

  @override
  Future<void> useWifi(bool on) async {}

  @override
  Future<void> openWifi() async => opened.add('wifi');

  @override
  Future<void> openSettings() async => opened.add('settings');

  @override
  Future<void> openPage(Uri page) async => opened.add('$page');

  @override
  Future<void> share(String text) async => opened.add(text);

  @override
  Future<void> keepAwake(bool on) async => isAwake = on;

  @override
  Future<Directory> folder() async => _folder;

  @override
  Future<bool> canSpeak(String language) async => hasVoice;

  @override
  Future<void> speak(String text, String language) async => spoken.add(text);

  @override
  Future<void> hush() async {}
}

const samsungLogin = SamsungLogin(token: 'pase', userId: 'usuario', email: 'alguien@example.com');

/// Todo lo que hace falta para una visita: una casa con su tele, su móvil y su Samsung.
class House {
  House._(this.tv, this.samsung, this.phone, this.folder, this._ports);

  /// Monta la casa. Se desmonta al acabar el test.
  static Future<House> build({String tizen = '6.5', int? year}) async {
    // Un puerto libre en el que la tele escuchará cuando se reinicie.
    final free = await ServerSocket.bind(tvHost, 0);
    final port = free.port;
    await free.close();
    final tv = await FakeTv.start(
      tizen: tizen,
      year: year ?? (tizen.startsWith('6') ? 2022 : 2023),
      address: InternetAddress(tvHost),
      installPort: port,
      remotePort: 0,
    );
    final samsung = await FakeSamsung.start();
    tv.samsungIssuers = samsung.issuers;
    final folder = Directory.systemTemp.createTempSync('casa');
    final house = House._(tv, samsung, FakePhone(folder), folder, (info: tv.infoPort, install: port));
    addTearDown(() async {
      for (final guide in house._guides) {
        guide.dispose();
      }
      await tv.stop();
      await samsung.stop();
      folder.deleteSync(recursive: true);
    });
    return house;
  }

  final FakeTv tv;
  final FakeSamsung samsung;
  final FakePhone phone;
  final Directory folder;
  final TvPorts _ports;
  final _guides = <Guide>[];

  /// Abre el instalador, que lleva dentro la versión [bundled] de la app.
  Future<Guide> openGuide({String? bundled = '0.1.0', Pace? pace, bool isSigned = true}) async {
    final guide = Guide(
      phone: phone,
      store: await Store.open(folder),
      source: TvAppSource(
        folder: folder,
        releases: Uri.parse('http://127.0.0.1:1/'),
        bundle: FakeBundle(bundled == null ? null : tvPackage(bundled, isSigned: isSigned)),
      ),
      samsung: SamsungCertificates(server: samsung.address, issuers: samsung.issuers, retryPause: Duration.zero),
      remote: (host, pass) => TvRemote(host, pass: pass, port: tv.remotePort!),
      pace: pace ?? fastPace(),
      ports: _ports,
    );
    _guides.add(guide);
    return guide;
  }
}

/// Alguien sentado delante de la tele, con su mando. Mira la pantalla del móvil y la de la tele, y hace lo que se le pide. En
/// [instead] se le puede decir que haga otra cosa en alguna pantalla.
class Person {
  Person(this.house, this.guide, {this.instead = const {}}) {
    guide.addListener(_notice);
  }

  final House house;
  final Guide guide;
  final Map<Screen, void Function(Person person)> instead;

  /// Las pantallas que ha visto, sin repetir seguidas.
  final seen = <Screen>[];
  final _end = Completer<void>();
  Set<Screen> _ends = const {};
  bool _isBusy = false;

  FakeTv get tv => house.tv;
  FakeMenu get menu => house.tv.menu;

  /// Cuántas veces ha visto [screen].
  int times(Screen screen) => seen.where((each) => each == screen).length;

  /// Sigue la guía hasta llegar a [end].
  Future<void> follow({Set<Screen> end = const {Screen.done}}) async {
    _ends = end;
    guide.open();
    await _end.future.timeout(const Duration(seconds: 12), onTimeout: () => fail('Se ha quedado en ${guide.screen}. Ha visto: $seen'));
  }

  void _notice() {
    final screen = guide.screen;
    if (seen.lastOrNull != screen) {
      seen.add(screen);
      _isBusy = false;
    }
    if (_ends.contains(screen)) {
      if (!_end.isCompleted) _end.complete();
      return;
    }
    // Contesta un instante después, como una persona, y una sola vez por pantalla o por casilla.
    if (_isBusy) return;
    _isBusy = true;
    Timer(const Duration(milliseconds: 3), () {
      _isBusy = false;
      if (guide.screen != screen || _end.isCompleted) return;
      (instead[screen] ?? (_) => act())(this);
      // Mientras espera a que el móvil o la tele acaben, no hace nada más.
      if (guide.screen == screen && screen != Screen.boxWithPhone && screen != Screen.boxByHand) _isBusy = true;
    });
  }

  void press(String keys) => keys.split(' ').map((key) => 'KEY_$key').forEach(menu.press);

  /// Va a [focus] en la ventana, mirando lo que se ilumina.
  void goTo(String focus) {
    while (int.tryParse(menu.focus) == null) {
      press(menu.focus == 'on' || menu.focus == 'off' ? 'DOWN' : 'UP');
    }
    if (focus == 'on') return press('UP');
    final target = focus == 'ok' ? 1 : int.parse(focus);
    while (int.parse(menu.focus) != target) {
      press(int.parse(menu.focus) < target ? 'RIGHT' : 'LEFT');
    }
    if (focus == 'ok') press('DOWN');
  }

  /// Hace lo que se le pide en la pantalla en la que está.
  void act() {
    switch (guide.screen) {
      case Screen.seeSettings:
        guide.answer(menu.isSettingsLit ? 0 : 1);
      case Screen.pressHome:
        while (menu.place != FakePlace.home) {
          press('HOME');
        }
        guide.answer(0);
      case Screen.whichHome:
        guide.pickHome(HomeKind.words);
      case Screen.chooseApps:
        press('RIGHT RIGHT');
        guide.answer(0);
      case Screen.chooseSettings:
        while (!menu.isSettingsLit) {
          press('DOWN');
        }
        press('ENTER');
        guide.answer(0);
      case Screen.typeCode:
        press('1 2 3 4 5');
        guide.answer(0);
      case Screen.window:
        guide.answer(menu.place == FakePlace.window ? 0 : 1);
      case Screen.chooseOn || Screen.pressAccept when menu.place != FakePlace.window:
        guide.answer(1);
      case Screen.chooseOn:
        goTo('on');
        press('ENTER');
        guide.answer(0);
      case Screen.boxWithPhone when guide.box > 0 && menu.boxes[guide.box - 1] != guide.addressParts[guide.box - 1]:
        guide.answer(1);
      case Screen.boxWithPhone:
        goTo('${guide.box}');
        guide.answer(0);
      case Screen.boxByHand:
        goTo('${guide.box}');
        press(guide.addressParts[guide.box].split('').join(' '));
        guide.answer(0);
      case Screen.compare:
        guide.answer(menu.isOn && listEquals(menu.boxes, guide.addressParts) ? 0 : 1);
      case Screen.pressAccept:
        goTo('ok');
        press('ENTER');
        guide.answer(0);
      case Screen.secondNotice:
        guide.answer(menu.place == FakePlace.notice ? 0 : 1);
      case Screen.turnOff || Screen.unplug:
        unawaited(tv.restart(time: const Duration(milliseconds: 700)));
      case Screen.stillBlack || Screen.turnOnTv:
        tv.switchOn();
        guide.answer(0);
      case Screen.account:
        unawaited(guide.signedIn(const SignedIn(samsungLogin)));
      case final screen when screen.turn != Turn.wait && screen != Screen.allow:
        guide.answer(0);
      default:
        break;
    }
  }
}
