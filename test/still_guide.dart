import 'dart:io';

import 'package:samsung_tv/samsung_tv.dart';
import 'package:streampockettv_installer/src/guide.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/store.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'person.dart';

const _tv = TvInfo(
  host: '192.168.1.40',
  id: 'uuid:0',
  name: 'Tele del salón',
  model: 'UE43BU8000KXXC',
  year: 2022,
  isDeveloperOn: true,
  developerHost: '192.186.1.34',
  isAwake: true,
);

const _other = TvInfo(
  host: '192.168.1.41',
  id: 'uuid:1',
  name: 'Dormitorio',
  model: 'TQ55S90D',
  year: 2024,
  isDeveloperOn: false,
  developerHost: '0.0.0.0',
  isAwake: true,
);

/// Una guía parada en una pantalla, para ver cómo queda.
class StillGuide extends Guide {
  StillGuide._({required super.phone, required super.store, required super.source});

  /// Se queda en [screen]. [box] y [home] eligen, en las que tienen varias versiones.
  static Future<StillGuide> at(Screen screen, {int box = 0, HomeKind home = HomeKind.words, bool isOther = false}) async {
    final folder = Directory.systemTemp.createTempSync('quieta');
    final guide = StillGuide._(
      phone: FakePhone(folder),
      store: await Store.open(folder),
      source: TvAppSource(folder: folder),
    );
    folder.deleteSync(recursive: true);
    return guide
      .._still = screen
      .._stillBox = box
      .._stillHome = home
      .._isOther = isOther;
  }

  /// Todas las pantallas con todas sus versiones.
  static Future<List<(String, StillGuide)>> all() async => [
    for (final screen in Screen.values)
      if (screen == Screen.chooseApps)
        for (final home in HomeKind.values) ('${screen.name}.${home.name}', await at(screen, home: home))
      else if (screen == Screen.found || screen == Screen.compare || screen == Screen.allowAgain)
        for (final isOther in [false, true]) ('${screen.name}${isOther ? '.2' : ''}', await at(screen, isOther: isOther))
      else if (screen == Screen.boxWithPhone || screen == Screen.boxByHand)
        for (final box in [0, 3]) ('${screen.name}.$box', await at(screen, box: box))
      else
        (screen.name, await at(screen)),
  ];

  /// Pasa a [screen], como cuando cambia sola.
  void show(Screen screen) {
    _still = screen;
    notifyListeners();
  }

  late Screen _still;
  int _stillBox = 0;
  HomeKind _stillHome = HomeKind.words;

  /// Si es la segunda versión, en las que tienen dos: con una tele más nueva, con varias teles, o con la ventana rellenada a mano.
  bool _isOther = false;
  final answers = <int>[];

  @override
  Screen get screen => _still;
  @override
  TvInfo? get tv => _tv;
  @override
  List<TvInfo> get tvs => switch (_still) {
    Screen.several => const [_tv, _other],
    Screen.allowAgain when _isOther => const [_tv, _other],
    _ => [_isOther ? _other : _tv],
  };
  @override
  List<String> get addressParts => const ['192', '168', '1', '34'];
  @override
  List<String> get tvParts => const ['192', '186', '1', '34'];
  @override
  List<bool> get wrong => const [false, true, false, false];
  @override
  bool get isFilledByPhone => !_isOther;
  @override
  int get box => _stillBox;
  @override
  HomeKind get home => _stillHome;
  @override
  double get progress => 0.62;
  @override
  DateTime? get until =>
      _still == Screen.unplug || _still == Screen.waiting ? DateTime.now().add(const Duration(seconds: 42, milliseconds: 500)) : null;
  @override
  bool get canGoBack => _still.phase == 2 && _still.turn != Turn.wait;
  @override
  void open() => notifyListeners();
  @override
  void answer(int button) => answers.add(button);
}
