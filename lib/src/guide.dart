import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:samsung_tv/samsung_tv.dart';

import 'phone.dart';
import 'screens.dart';
import 'store.dart';
import 'tv_app.dart';

/// Los tiempos de la guía. En los tests son casi cero.
class Pace {
  const Pace({
    this.look = const Duration(seconds: 3),
    this.call = const Duration(seconds: 5),
    this.moreTvs = const Duration(seconds: 9),
    this.search = const Duration(seconds: 14),
    this.beforeNotice = const Duration(seconds: 5),
    this.notice = const Duration(seconds: 60),
    this.page = const Duration(seconds: 4),
    this.key = const Duration(milliseconds: 300),
    this.check = const Duration(seconds: 15),
    this.black = const Duration(seconds: 75),
    this.closed = const Duration(minutes: 2),
    this.busy = const Duration(minutes: 2),
    this.unplugged = const Duration(minutes: 1),
    this.permission = const Duration(minutes: 1),
    this.again = const Duration(seconds: 20),
    this.awake = const Duration(minutes: 15),
  });

  /// Cada cuánto se le pregunta a la tele cómo está, y cuánto se espera a que atienda.
  final Duration look;
  final Duration call;

  /// Lo más que se espera, encontrada una tele, por si hay más: preguntar a toda la casa tarda unos ocho segundos. Y lo que se busca
  /// antes de decir que no aparece.
  final Duration moreTvs;
  final Duration search;

  /// Lo que se tarda en pedirle permiso a la tele, para que a la persona le dé tiempo a mirarla, y lo que se espera la respuesta.
  final Duration beforeNotice;
  final Duration notice;

  /// Lo que tarda la tele en cambiar de pantalla, y lo que se espera entre dos teclas: con menos, se salta alguna.
  final Duration page;
  final Duration key;

  /// Lo que se espera a que la tele diga que ha guardado el número.
  final Duration check;

  /// Al reiniciarla: cuánto puede no contestar, y cuánto puede contestar sin dejar instalar.
  final Duration black;
  final Duration closed;

  /// Cuánto se insiste con una tele que está atendiendo a otro.
  final Duration busy;

  /// Cuánto tiene que estar desenchufada.
  final Duration unplugged;

  /// Cada cuánto se prueba un permiso de Samsung que aún no vale, y cuánto se espera para repetir algo que ha fallado sin motivo.
  final Duration permission;
  final Duration again;

  /// Cuánto se deja encendida la pantalla del móvil sin que nadie haga nada.
  final Duration awake;
}

/// Hace el mando de la tele de una dirección: así los tests ponen otro puerto.
typedef RemoteMaker = TvRemote Function(String host, String pass);

/// Los puertos de la tele. Solo cambian en los tests.
typedef TvPorts = ({int info, int install});

/// Las tres clases de pantalla de inicio que hay en las teles de 2022 en adelante.
enum HomeKind {
  /// Tres palabras en el centro: «Para usted», «Directo» y «Aplic.». Teles de 2022 a 2025 al día.
  words,

  /// Una barra de iconos arriba. Teles de 2026.
  icons,

  /// Una fila de apps que empieza por «APPS». Teles de 2022 y 2023 que nunca se han actualizado.
  tile,
}

/// La guía: en qué pantalla se está y a cuál se va. No sabe nada de cómo se pintan.
///
/// Lo que manda es lo que dice la tele, no lo que se recuerda: en cuanto se ve que algo ya está hecho, se pasa a lo siguiente. Lo que
/// la tele no dice, como si ha salido una ventana, se le pregunta a la persona. Y el móvil hace todo lo que puede hacer él, siempre
/// que la persona pueda verlo y decir que no.
class Guide extends ChangeNotifier {
  Guide({
    required this.phone,
    required this.store,
    required this.source,
    SamsungCertificates? samsung,
    RemoteMaker? remote,
    this.pace = const Pace(),
    this.ports = (info: infoPort, install: installPort),
  }) : _samsung = samsung ?? SamsungCertificates(),
       _makeRemote = remote ?? ((host, pass) => TvRemote(host, pass: pass));

  final Phone phone;
  final Store store;
  final TvAppSource source;
  final Pace pace;
  final TvPorts ports;
  final SamsungCertificates _samsung;
  final RemoteMaker _makeRemote;

  Screen _screen = Screen.looking;

  /// Cambia cada vez que se cambia de pantalla: lo que estuviera en marcha en la anterior ve que ya no pinta nada.
  int _visit = 0;
  int _searchVisit = 0;
  bool _isDisposed = false;

  /// Las pantallas por las que se ha pasado, para poder volver.
  final _past = <Screen>[];

  Future<TvPackage?>? _latest;
  Future<Wallet>? _wallet;
  TvRemote? _remote;
  TvInstaller? _installer;

  /// Las teles que han dicho que no son la suya.
  final _discarded = <String>{};
  int _allowTries = 0;
  int _driveTries = 0;
  int _codeTries = 0;
  int _compareTries = 0;
  int _boxTries = 0;
  int _unplugTries = 0;
  int _certificateTries = 0;
  int _permissionTries = 0;
  int _offlineTries = 0;
  int _lostTries = 0;
  int _sleepTries = 0;
  bool _isFilledByPhone = false;
  bool _isWriting = false;
  bool _hasSeenVpn = false;

  /// Si la persona ya ha dicho que la tele está encendida: las hay que dicen otra cosa.
  bool _isSurelyOn = false;

  /// Si la tele ha dicho que tiene el número bien. Hay teles que no lo cuentan hasta reiniciarse.
  bool _isConfirmed = false;

  /// Si hay que reiniciar la tele aunque atienda, porque no instala nada hasta entonces.
  bool _mustRestart = false;

  /// El identificador de Samsung de la tele, el que va en el certificado. No se guarda ni se enseña.
  String _deviceId = '';

  /// La entrada en Samsung, hasta que dé los certificados. No se guarda.
  SamsungLogin? _login;
  Timer? _awake;

  Screen get screen => _screen;

  /// La tele elegida.
  TvInfo? get tv => _tv;
  TvInfo? _tv;

  /// Las que se han encontrado.
  List<TvInfo> get tvs => List.unmodifiable(_tvs);
  final _tvs = <TvInfo>[];

  /// Las cuatro partes del número que hay que escribir en la tele, que es la dirección de este móvil, y las que tiene ahora.
  List<String> get addressParts => _partsOf(_isReversed ? _reversed(_address) : _address);
  List<String> get tvParts => _partsOf(_tv?.developerHost ?? '');
  String _address = '';

  /// Las teles en árabe o en hebreo guardan el número del revés: se les da ya del revés, para que quede bien.
  bool _isReversed = false;

  /// Cuáles de las cuatro están mal en la tele.
  List<bool> get wrong => wrongParts(_tv?.developerHost ?? '', _address);

  /// La casilla que toca, de 0 a 3.
  int get box => _box;
  int _box = 0;

  /// Cómo es la pantalla de inicio de la tele.
  HomeKind get home => _home;
  HomeKind _home = HomeKind.words;

  /// Si el móvil puede hacer de mando.
  bool get usesPhone => _remote?.isConnected ?? false;

  /// Si la ventana la ha rellenado el móvil: entonces «Aceptar» está ya marcado en la tele.
  bool get isFilledByPhone => _isFilledByPhone;

  /// Lo que lleva instalado, de 0 a 1.
  double get progress => _progress;
  double _progress = 0;

  /// Si la app que hay que borrar de la tele es la nuestra, y no una cualquiera para hacer sitio.
  bool get deletesOwn => _deletesOwn;
  bool _deletesOwn = false;

  /// Hasta cuándo hay que esperar, en las pantallas con cuenta atrás.
  DateTime? get until => _until;
  DateTime? _until;

  /// La versión que se instala.
  String get version => _version;
  String _version = '';
  bool _isUpdate = false;

  /// La versión de Tizen y lo último que ha fallado, para quien ayude. No lleva claves ni el identificador de la tele.
  String get tizen => _tizen;
  String _tizen = '';
  String get lastProblem => _lastProblem;
  String _lastProblem = '';
  String get address => _address;

  /// Lo que ha ido pasando y cuándo, para quien ayude: no lleva direcciones, ni nombres, ni identificadores.
  String get diary => _diary.join('\n');
  final _diary = <String>[];
  final _clock = Stopwatch()..start();
  String _lastState = '';

  /// Si esta tele va a pedir una cuenta de Samsung: conviene que la persona lo sepa antes de empezar.
  bool willAskAccount(TvInfo tv) => (tv.year ?? 2022) >= 2023 && (store.tv(tv.id)?.version ?? '').isEmpty;

  /// Si se puede volver a la pantalla anterior.
  bool get canGoBack => _past.isNotEmpty && _screen.turn != Turn.wait;

  // --- Empezar

  /// Mira qué hay guardado y enseña la primera pantalla.
  void open() => _start(_open());

  Future<void> _open() async {
    final latest = _latest = source.latest();
    final finished = store.tvs.where((tv) => tv.version.isNotEmpty).toList();
    if (finished.isEmpty) return _go(store.tvs.isEmpty ? Screen.welcome : Screen.resume);
    _go(Screen.looking);
    final isHere = _stay();
    final package = await latest;
    final gone = await _firstWithout(finished);
    if (!isHere()) return;
    _version = package?.version ?? finished.first.version;
    final old = finished.where((tv) => compareVersions(_version, tv.version) > 0).firstOrNull;
    _known = gone ?? old ?? finished.first;
    if (gone != null) return _go(Screen.appGone);
    if (old != null) return _go(Screen.newVersion);
    _go(hasUnfinished ? Screen.resume : Screen.upToDate);
  }

  /// La primera de [tvs] que dice que ya no tiene la app: las actualizaciones grandes la borran. Si no contesta, se supone que sí está.
  Future<KnownTv?> _firstWithout(List<KnownTv> tvs) async {
    for (final known in tvs) {
      final tv = await TvInfo.read(known.host, port: ports.info, timeout: const Duration(seconds: 2));
      if (tv?.id == known.id && await TvInfo.versionOf(known.host, _appIdOf(known), port: ports.info) == '') return known;
    }
    return null;
  }

  /// La tele de la que se habla al volver otro día.
  KnownTv? _known;

  /// Su nombre, si hay más de una: así se sabe cuál hay que encender.
  String get knownName => store.tvs.length > 1 ? _known?.name ?? '' : '';

  /// Si la última tele que se empezó a preparar se quedó a medias.
  bool get hasUnfinished => store.tvs.firstOrNull?.version.isEmpty ?? false;

  /// Lo que hace cada botón de la pantalla en la que se está: 0 es el principal y 1, el otro.
  void answer(int button) {
    switch ((_screen, button)) {
      case (Screen.welcome, _) || (Screen.upToDate, 1) || (Screen.resume, 1):
        _isUpdate = _hasSeenVpn = false;
        _discarded.clear();
        // La primera vez, un iPhone pregunta si la app puede ver los aparatos de la casa: mejor avisar antes.
        _go(phone.isIPhone && store.tvs.isEmpty ? Screen.askNetwork : Screen.searching);
      case (Screen.askNetwork, _):
        _go(Screen.searching);
      case (Screen.turnOnTv, _):
        _isSurelyOn = true;
        _go(Screen.searching);
      case (Screen.networkDenied, _):
        _start(phone.openSettings());
      case (Screen.tooOld, _):
        _discarded.add(_tv!.id);
        _go(Screen.searching);
      case (Screen.resume, _):
        _start(_findKnown(store.tvs.first));
      case (Screen.newVersion, 0) || (Screen.appGone, _):
        _start(_findKnown(_known!));
      case (Screen.newVersion, _):
        _go(Screen.resume);
      case (Screen.numberChanged, 0):
        _start(_prepare());

      case (Screen.found, 0):
        _start(_choose(_tvs.first));
      case (Screen.found || Screen.several, _):
        _discarded.addAll(_tvs.map((tv) => tv.id));
        _go(Screen.searching);
      case (Screen.noWifi || Screen.lostWifi, _) || (Screen.notFoundWifi, 1):
        _start(phone.openWifi());
      case (Screen.notFoundOn, _):
        _go(Screen.notFoundWifi);
      case (Screen.notFoundWifi, _):
        _go(Screen.notFoundRestart);
      case (Screen.notFoundRestart || Screen.vpn, _):
        _discarded.clear();
        _go(Screen.searching);

      case (Screen.allow, _):
        _notAllowed();
      case (Screen.allowAgain, 0) || (Screen.allowDenied, 1):
        _go(Screen.allow);
      case (Screen.allowAgain, _) when _tvs.length > 1:
        _go(Screen.several);
      case (Screen.allowAgain || Screen.allowDenied, _):
        _go(Screen.pressHome);

      case (Screen.seeSettings, 0):
        _go(Screen.typing);
      case (Screen.seeSettings, _):
        // Si el menú ya estaba abierto, el botón de la casa lo ha cerrado: a la segunda se abre.
        _go(_driveTries < 2 ? Screen.opening : Screen.pressHome);
      case (Screen.pressHome, _):
        _go(_home == HomeKind.icons ? Screen.chooseApps : Screen.whichHome);
      case (Screen.chooseApps, _):
        _home == HomeKind.tile ? _typeCode() : _go(Screen.chooseSettings);
      case (Screen.chooseSettings, 0):
        _typeCode();
      case (Screen.chooseSettings, _):
        _go(Screen.pressHome);
      case (Screen.showNumbers, _):
        _go(Screen.typeCode);
      case (Screen.typeCode, _):
        _go(Screen.window);

      case (Screen.window, 0):
        _go(usesPhone && _compareTries == 0 ? Screen.writing : Screen.chooseOn);
      case (Screen.window, _):
        _codeTries++;
        _go(switch (_codeTries) {
          // A veces la tele se salta las primeras teclas: se repiten, de otra manera.
          1 when usesPhone => Screen.typing,
          // Ya ha llegado la persona con su mando al sitio bueno: que escriba también ella.
          3 when usesPhone => Screen.showNumbers,
          >= 4 => Screen.noWindow,
          _ => Screen.otherWay,
        });
      case (Screen.otherWay, _):
        _go(Screen.pressHome);
      case (Screen.noWindow, _):
        _start(_decide());

      case (Screen.chooseOn, 0):
        _box = _boxTries = 0;
        _go(usesPhone && _compareTries < 2 ? Screen.boxWithPhone : Screen.boxByHand);
      case (Screen.boxWithPhone, 0):
        _start(_writeBox());
      case (Screen.boxWithPhone, _):
        // No ha salido el número: se escribe otra vez, de otra manera; y si no, con el mando.
        if (_box > 0) _box--;
        ++_boxTries < 2 ? notifyListeners() : _go(Screen.boxByHand);
      case (Screen.boxByHand, 0):
        _nextBox();
      case (Screen.boxByHand, _):
        if (_box > 0) _box--;
        notifyListeners();
      case (Screen.compare, 0):
        _go(_isFilledByPhone && usesPhone ? Screen.checking : Screen.pressAccept);
      case (Screen.compare, _):
        _compareTries++;
        _isFilledByPhone = false;
        _go(Screen.chooseOn);
      case (Screen.pressAccept, 0):
        _isFilledByPhone = false;
        _go(Screen.checking);
      case (Screen.chooseOn || Screen.pressAccept, _):
        // Se ha cerrado la ventana. Siguen en los ajustes de las apps: basta con escribir otra vez el código. Y como algo no ha ido
        // bien, esta vez la ventana se rellena casilla a casilla.
        _codeTries = 0;
        if (_compareTries == 0) _compareTries = 1;
        _typeCode();
      case (Screen.secondNotice, 0):
        _go(Screen.halfDone);
      case (Screen.secondNotice, _):
        _go(Screen.pressAccept);
      case (Screen.wrongNumber || Screen.notSaved, _):
        _start(_prepare());
        // Rellenada por el móvil no ha salido bien: ahora, casilla a casilla.
        _compareTries = 1;
      case (Screen.halfDone, _):
        _restartTv();

      case (Screen.turnOff, _):
        _go(Screen.unplug);
      case (Screen.startingUp, _):
        _go(Screen.stillBlack);
      case (Screen.stillBlack, _):
        _start(_decide());
      case (Screen.onlyAsleep, _):
        // Hay teles que con el botón solo se duermen, por mucho que se apriete.
        _go(++_sleepTries < 2 ? Screen.turnOff : Screen.unplug);
      case (Screen.unplug, 1):
        _go(Screen.turnOff);
      case (Screen.unplug, _):
        _unplugTries++;
        _mustRestart = false;
        _go(Screen.startingUp);
      case (Screen.updateTv, _):
        _unplugTries = 0;
        _restartTv();

      case (Screen.account, 1):
        _go(Screen.noAccount);
      case (Screen.noEmail, 0):
        _start(phone.openPage(Uri.https('account.samsung.com')));
      case (Screen.noEmail, _) || (Screen.noAccount, 1):
        _go(Screen.account);
      case (Screen.tooManyTries || Screen.samsungDown || Screen.phoneOffline, _) when _login != null:
        // La contraseña y el código ya los ha puesto: no se le piden otra vez.
        _start(_askCertificates(_login!));
      case (Screen.accountRefused || Screen.tooManyTries || Screen.samsungDown || Screen.phoneOffline, _):
        _go(Screen.account);

      case (Screen.lostTv || Screen.tvOffline || Screen.tvClock || Screen.howToDelete, _) || (Screen.noSpace, 1):
        _start(_install());
      case (Screen.trouble, 0):
        // No se sabe qué ha pasado: se mira cómo está la tele y se sigue por lo que le falte.
        _lostTries = 0;
        _tv == null ? _go(Screen.searching) : _start(_decide());
      case (Screen.noSpace, _):
        _deletesOwn = false;
        _go(Screen.howToDelete);
      case (Screen.oldCopy, _):
        _start(_replaceOldCopy());
      case (Screen.done, 1):
        _go(Screen.anotherDay);
      default:
        // Los demás los hace la pantalla: cerrar la app, compartir…
        break;
    }
  }

  /// Vuelve a la pantalla anterior. Falso si no hay ninguna: entonces se sale de la app.
  bool back() {
    if (_past.isEmpty) return false;
    // Mientras trabaja el móvil no se vuelve atrás, para no dejar nada a medias en la tele.
    if (_screen.turn != Turn.wait) _go(_past.removeLast(), isBack: true);
    return true;
  }

  /// Empieza desde el principio, con otra tele o con la misma.
  void restart() {
    _past.clear();
    _go(Screen.welcome, isBack: true);
  }

  /// Se acaba por hoy, en un móvil que no deja que la app se cierre sola.
  void leave() => _go(Screen.leave);

  /// La persona ha vuelto a la app.
  void resumed() {
    if (_screen == Screen.leave) return open();
    // Al cambiar de app, el móvil corta las conexiones: el mando vuelve a entrar con su pase, sin preguntar nada en la tele.
    _start(_remote?.reconnect() ?? Future.value());
  }

  // --- 1. Encontrar la tele

  static const _searchScreens = {Screen.searching, Screen.notFoundOn, Screen.notFoundWifi, Screen.notFoundRestart};

  /// Elige una de las que han salido.
  void pick(TvInfo tv) => _start(_choose(tv));

  /// Busca teles hasta que aparezca alguna. Sigue buscando mientras se le hacen preguntas a la persona: muchas veces la tele aparece
  /// mientras las lee.
  Future<void> _find() async {
    final visit = ++_searchVisit;
    bool isSearching() => !_isDisposed && visit == _searchVisit && _searchScreens.contains(_screen);
    _tvs.clear();
    // Ya no hay ninguna que enseñar: a esas pantallas no se puede volver.
    _past.removeWhere(const {Screen.found, Screen.several}.contains);
    void show() {
      if (isSearching()) _go(_tvs.length == 1 ? Screen.found : Screen.several);
    }

    _start(
      _pause(pace.search).then((_) async {
        final connection = await phone.connection();
        if (!isSearching() || _tvs.isNotEmpty || _screen != Screen.searching) return;
        // No aparece ninguna: se dice, y se sigue buscando.
        if (!connection.isAllowed) return _go(Screen.networkDenied);
        if (!connection.hasVpn || _hasSeenVpn) return _go(Screen.notFoundOn);
        _hasSeenVpn = true;
        _go(Screen.vpn);
      }),
    );
    while (isSearching()) {
      // Cada vuelta, en la red en la que esté ahora: puede que la acaben de cambiar.
      await phone.useWifi(true);
      final networks = (await phone.connection()).networks;
      if (!isSearching()) return;
      if (networks.isEmpty) return _go(Screen.noWifi, isBack: true);
      await for (final tv in findTvs(networks, port: ports.info)) {
        if (!isSearching()) return;
        if (_discarded.contains(tv.id) || _tvs.any((known) => known.id == tv.id)) continue;
        _tvs.add(tv);
        if (_tvs.length > 1) continue;
        _start(_pause(pace.moreTvs).then((_) => show()));
      }
      // Ya se ha preguntado a toda la casa.
      if (_tvs.isNotEmpty) return show();
      await _pause(pace.look);
    }
  }

  /// Espera a que se arregle lo que le pasaba a la conexión del móvil, y vuelve a buscar. Una wifi tarda unos segundos en encenderse.
  Future<void> _waitPhone() async {
    final isHere = _stay();
    while (isHere()) {
      await _pause(pace.look);
      final connection = await phone.connection();
      final isFixed = connection.networks.isNotEmpty && connection.isAllowed && (_screen != Screen.vpn || !connection.hasVpn);
      if (isFixed && isHere()) return _go(Screen.searching, isBack: true);
    }
  }

  /// Espera a que aparezca la tele que se estaba usando, y sigue.
  Future<void> _waitTv() async {
    final isHere = _stay();
    final id = _tv?.id ?? store.tvs.first.id;
    while (isHere()) {
      await _pause(pace.look);
      if (!isHere()) return;
      if ((await phone.connection()).networks.isEmpty && isHere()) return _go(Screen.noWifi);
      final tv = await _locate(id);
      if (tv != null && tv.isAwake && isHere()) return _choose(tv);
    }
  }

  Future<void> _choose(TvInfo tv) async {
    _tv = tv;
    if (tv.year case final year? when year < 2022) return _go(Screen.tooOld);
    // Hacer la clave tarda unos segundos: se va haciendo mientras la persona prepara la tele.
    if ((tv.year ?? 2023) >= 2023) _openWallet().ignore();
    if (tv.id != _lastId) {
      // Otra tele: lo que se llevaba contado era de la anterior.
      _unplugTries = _sleepTries = _permissionTries = _offlineTries = _lostTries = _certificateTries = 0;
      _isReversed = _mustRestart = false;
      _lastId = tv.id;
    }
    final known = store.tv(tv.id);
    await store.rememberTv(known?.copyWith(host: tv.host, name: tv.name) ?? KnownTv(id: tv.id, host: tv.host, name: tv.name));
    await _closeTv();
    await _decide();
  }

  String _lastId = '';

  /// Busca una tele que ya se conoce: primero donde estaba, y si no, en toda la red.
  Future<void> _findKnown(KnownTv known) async {
    _isUpdate = known.version.isNotEmpty;
    _go(Screen.looking);
    final isHere = _stay();
    await phone.useWifi(true);
    var tv = await TvInfo.read(known.host, port: ports.info);
    if (tv?.id != known.id) tv = await _locate(known.id);
    if (!isHere()) return;
    if (tv == null) return _go((await phone.connection()).networks.isEmpty ? Screen.noWifi : Screen.turnOnTv);
    await _choose(tv);
  }

  /// La clave y los certificados. Si no se han podido abrir, la próxima vez se prueba de nuevo.
  Future<Wallet> _openWallet() async {
    try {
      return await (_wallet ??= store.wallet());
    } catch (_) {
      _wallet = null;
      rethrow;
    }
  }

  /// Dónde está ahora la tele [id], si está.
  Future<TvInfo?> _locate(String id) async {
    await for (final tv in findTvs((await phone.connection()).networks, port: ports.info)) {
      if (tv.id == id) return tv;
    }
    return null;
  }

  // --- Qué le falta a la tele

  /// Mira cómo está la tele y va a lo que le falte.
  Future<void> _decide() async {
    if (_screen != Screen.looking) _go(Screen.looking);
    final isHere = _stay();
    await phone.useWifi(true);
    final obstacle = await _readAddress();
    if (!isHere()) return;
    if (obstacle != null) return _go(obstacle);
    final setup = await _setup();
    if (!isHere()) return;
    // Apagada con el mando sigue contestando, pero no se puede hacer nada con ella.
    if (setup != null && setup != Setup.ready && !_tv!.isAwake && !_isSurelyOn) return _go(Screen.turnOnTv);
    switch (setup) {
      case null:
        _go(Screen.turnOnTv);
      case Setup.ready:
        await _install();
      case Setup.busy:
        _go(Screen.busy);
      case Setup.restart:
        _restartTv();
      case Setup.otherAddress || Setup.developerOff when _isUpdate:
        _go(Screen.numberChanged);
      case Setup.otherAddress || Setup.developerOff:
        if (!await _isThereAlready() && isHere()) await _prepare();
    }
  }

  /// Si la tele dice, sin estar preparada, que ya tiene la última: la puso otro móvil, y no hay que hacer nada.
  Future<bool> _isThereAlready() async {
    final isHere = _stay();
    final there = await TvInfo.versionOf(_tv!.host, _appIdOf(store.tv(_tv!.id)!), port: ports.info) ?? '';
    if (!isHere() || there.isEmpty) return false;
    final package = await (_latest ??= source.latest());
    if (!isHere() || package == null || compareVersions(there, package.version) < 0) return false;
    _version = there;
    await _remember((known) => known.copyWith(version: there));
    _known = store.tv(_tv!.id);
    if (isHere()) _go(Screen.upToDate);
    return true;
  }

  /// Mira la dirección de este móvil, tal como la ve la tele. Si no se sabe, da la pantalla que lo explica.
  Future<Screen?> _readAddress() async {
    final host = _tv!.host;
    final connection = await phone.connection();
    final own = await phone.addressFor(host) ?? connection.networks.where((network) => network.contains(host)).firstOrNull?.address;
    // Con una VPN, la dirección con la que sale el móvil no es la de casa: escrita en la tele, no serviría.
    if (own == null || !connection.networks.any((network) => network.address == own)) {
      return connection.hasVpn ? Screen.vpn : Screen.noWifi;
    }
    _address = own;
    return null;
  }

  /// Cómo está la tele. Nulo si no contesta.
  Future<Setup?> _setup() async {
    final problem = await _call();
    if (problem == null) return Setup.ready;
    final tv = await TvInfo.read(_tv!.host, port: ports.info);
    _noteTv(tv, problem);
    if (tv == null) return null;
    _tv = tv;
    if (_address.isNotEmpty && tv.developerHost == _reversed(_address) && tv.developerHost != _address) _isReversed = true;
    return setupOf(tv, phone: _address, problem: problem);
  }

  /// Llama al puerto de instalar. Nulo si la tele atiende: es la única prueba de que está preparada.
  Future<TvProblem?> _call() async {
    try {
      await _tvInstaller.check();
      return null;
    } on TvException catch (error) {
      return error.problem;
    }
  }

  TvInstaller get _tvInstaller => _installer ??= TvInstaller(_tv!.host, port: ports.install, patience: pace.call);

  // --- 2. Preparar la tele

  Future<void> _prepare() async {
    _allowTries = _driveTries = _codeTries = _compareTries = 0;
    _isFilledByPhone = _isConfirmed = false;
    _home = _tv!.hasIconMenu ? HomeKind.icons : HomeKind.words;
    final pass = store.tv(_tv!.id)?.pass ?? '';
    if (!usesPhone && pass.isNotEmpty) {
      // La tele ya dejó pasar a este móvil: no suele volver a preguntar.
      if (_screen != Screen.looking) _go(Screen.looking);
      final isHere = _stay();
      _remote = _makeRemote(_tv!.host, pass);
      await _remote!.reconnect();
      if (!isHere()) return;
    }
    // El número del móvil puede haber cambiado desde la última vez.
    final obstacle = await _readAddress();
    if (obstacle != null) return _go(obstacle);
    usesPhone ? _reachSettings() : _go(Screen.allow);
  }

  /// Le pide a la tele que deje al móvil hacer de mando.
  Future<void> _askAllow() async {
    final isHere = _stay();
    await _pause(pace.beforeNotice);
    if (!isHere()) return;
    final remote = _makeRemote(_tv!.host, store.tv(_tv!.id)?.pass ?? '');
    final answer = await remote.connect(patience: pace.notice);
    _note('remote: ${answer.name}');
    // Puede que haya dicho en el móvil que no veía el aviso, y un momento después lo haya visto.
    final isAsking = !_isDisposed && (_screen == Screen.allow || _screen == Screen.allowAgain);
    final isInTime = isHere() || (answer == RemoteAnswer.accepted && isAsking);
    if (!isInTime) return remote.close();
    switch (answer) {
      case RemoteAnswer.accepted:
        _remote = remote;
        await _remember((known) => known.copyWith(pass: remote.pass));
        _reachSettings();
      case RemoteAnswer.ignored:
        _notAllowed();
      case RemoteAnswer.denied:
        _go(Screen.allowDenied);
      case RemoteAnswer.unavailable:
        _go(Screen.pressHome);
    }
  }

  /// Nadie ha dicho que sí en la tele. La primera vez se ofrece mandar otra vez el aviso; a la segunda, se sigue con el mando.
  void _notAllowed() => _go(++_allowTries < 2 ? Screen.allowAgain : Screen.allowDenied);

  /// En las teles con las tres palabras, llega el móvil solo. En las demás el menú cambia demasiado: lo hace la persona.
  void _reachSettings() => _go(_home == HomeKind.words ? Screen.opening : Screen.pressHome);

  /// La persona dice cómo es la pantalla de inicio de su tele.
  void pickHome(HomeKind home) {
    _home = home;
    _go(Screen.chooseApps);
  }

  /// Abre las apps y baja hasta el final, donde están sus ajustes. Baja de más a propósito: el final siempre es el mismo sitio, y
  /// los ajustes están justo encima. Todo son flechas, que no cambian nada: hasta que la persona no diga que lo ve, no se entra.
  Future<void> _driveToSettings() async {
    final isHere = _stay();
    _driveTries++;
    // La tele se come las primeras teclas si aún está quitando el aviso.
    await _pause(pace.look);
    if (!isHere()) return;
    await _press([RemoteKey.home]);
    await _pause(pace.page);
    if (!isHere()) return;
    await _press([RemoteKey.right, RemoteKey.right]);
    await _pause(pace.page);
    if (!isHere()) return;
    await _press(List.filled(28, RemoteKey.down));
    await _press([RemoteKey.up]);
    if (isHere()) _go(usesPhone ? Screen.seeSettings : Screen.pressHome);
  }

  void _typeCode() => _go(usesPhone && _codeTries < 3 ? Screen.typing : Screen.showNumbers);

  /// Escribe 1 2 3 4 5. Si se viene de [Screen.seeSettings], antes hay que entrar en los ajustes, que solo están iluminados.
  Future<void> _driveCode({required bool enters}) async {
    final isHere = _stay();
    if (enters) {
      await _press([RemoteKey.enter]);
      await _pause(pace.page);
      if (!isHere()) return;
    }
    // La segunda vez, de otra manera: hay teles que quieren apretar y soltar por separado.
    await _press(RemoteKey.digits('12345'), isHeld: _codeTries.isOdd);
    await _pause(pace.page);
    if (isHere()) _go(Screen.window);
  }

  /// Rellena la ventana: «On», las cuatro casillas y, sin pulsarlo, «Aceptar». Se abre con «On» ya marcado. De ahí se cae en la
  /// tercera casilla, y desde la última, en «Cancelar»: por eso se va después a la izquierda. Ni una tecla de más hacia los lados,
  /// porque se ha visto dar la vuelta y acabar en «Off».
  Future<void> _driveWindow() async {
    final isHere = _stay();
    await _press([RemoteKey.up, RemoteKey.up, RemoteKey.enter]);
    await _pause(pace.key);
    await _press([RemoteKey.down, RemoteKey.left, RemoteKey.left]);
    for (final (index, part) in addressParts.indexed) {
      if (!isHere()) return;
      _box = index;
      notifyListeners();
      if (index > 0) await _press([RemoteKey.right]);
      await _press(RemoteKey.digits(part));
      await _pause(pace.key);
    }
    await _press([RemoteKey.down, RemoteKey.left]);
    if (!isHere()) return;
    _isFilledByPhone = usesPhone;
    _go(usesPhone ? Screen.compare : Screen.chooseOn);
  }

  Future<void> _writeBox() async {
    // Tarda un segundo, y es normal volver a tocar el botón.
    if (_isWriting) return;
    _isWriting = true;
    final isHere = _stay();
    final isWritten = await _press(RemoteKey.digits(addressParts[_box]), isHeld: _boxTries.isOdd).whenComplete(() => _isWriting = false);
    if (!isHere()) return;
    isWritten ? _nextBox() : _go(Screen.boxByHand);
  }

  void _nextBox() {
    if (_box == 3) return _go(Screen.compare);
    _box++;
    notifyListeners();
  }

  Future<bool> _press(Iterable<String> keys, {bool isHeld = false}) async =>
      await _remote?.press(keys, pause: pace.key, isHeld: isHeld) ?? false;

  /// Mientras la persona hace algo en la ventana, mira si la tele ya ha guardado el número: entonces no hace falta nada más.
  Future<void> _watchNumber() async {
    final isHere = _stay();
    while (isHere()) {
      await _pause(pace.look);
      if (!isHere()) return;
      final tv = await TvInfo.read(_tv!.host, port: ports.info);
      if (!isHere() || tv == null || !tv.isDeveloperOn || tv.developerHost != _address) continue;
      _isFilledByPhone = false;
      return _go(Screen.checking);
    }
  }

  /// Comprueba si la tele ha guardado el número.
  Future<void> _checkNumber() async {
    final isHere = _stay();
    final before = _tv?.developerHost;
    final wasOn = _tv?.isDeveloperOn ?? false;
    // Lo ha rellenado el móvil y la persona ha dicho que está bien: «Aceptar» ya está marcado.
    if (_isFilledByPhone) await _press([RemoteKey.enter]);
    final end = DateTime.now().add(pace.check);
    do {
      await _pause(pace.look);
      final setup = await _setup();
      if (!isHere()) return;
      final tv = _tv!;
      switch (setup) {
        case Setup.ready:
          // Ya estaba encendido de antes: con cambiar el número ha bastado.
          return _install();
        case Setup.restart || Setup.busy:
          _isConfirmed = true;
          return _go(Screen.halfDone);
        case Setup.otherAddress when !wasOn || tv.developerHost != before:
          return _isReversed ? await _prepare() : _go(Screen.wrongNumber);
        case Setup.otherAddress || Setup.developerOff || null:
          break;
      }
    } while (DateTime.now().isBefore(end));
    // Que no diga nada no es un fallo: hay teles que no lo cuentan hasta reiniciarse.
    if (isHere()) _go(Screen.secondNotice);
  }

  // --- 3. Apagar y encender

  /// Lo normal es dejar pulsado el botón de encender. Las The Frame así casi nunca se reinician: se desenchufan.
  void _restartTv() => _go(_tv!.isFrame ? Screen.unplug : Screen.turnOff);

  /// Vigila la tele mientras se apaga y se enciende, y va cambiando de pantalla sola.
  Future<void> _watchRestart() async {
    final isHere = _stay();
    final start = DateTime.now();
    var (silent, asleep, off, other) = (0, 0, 0, 0);
    DateTime? closedSince;
    while (isHere()) {
      // Mientras tienen el botón apretado se mira más a menudo: en cuanto se apague hay que decirlo, para que no aprieten otra vez.
      await _pause(_screen == Screen.turnOff || _screen == Screen.unplug ? pace.look ~/ 3 : pace.look);
      if (!isHere()) return;
      final tv = await TvInfo.read(_tv!.host, port: ports.info, timeout: const Duration(seconds: 2));
      if (!isHere()) return;
      // Si no contesta tampoco va a atender. Aun así se prueba alguna vez, por si eso es lo primero que vuelve.
      final isWorthTrying = !_mustRestart && (tv != null || silent % 3 == 2);
      final problem = isWorthTrying ? await _call() : TvProblem.unreachable;
      if (!isHere()) return;
      if (problem == null) return _install();
      _noteTv(tv, problem);
      if (tv != null) _tv = tv;
      final isAwake = tv != null && tv.isAwake;
      final hasNetwork = tv != null || (await phone.connection()).networks.isNotEmpty;
      if (!isHere()) return;
      // Le cuelga a este móvil: puede que ahora tenga otro número.
      if (problem == TvProblem.rejected) await _readAddress();
      silent = tv == null ? silent + 1 : 0;
      if (silent >= 2) _mustRestart = false;
      asleep = tv != null && !tv.isAwake ? asleep + 1 : 0;
      off = isAwake && !tv.isDeveloperOn ? off + 1 : 0;
      other = isAwake && tv.isDeveloperOn && tv.developerHost != _address ? other + 1 : 0;
      switch (_screen) {
        case Screen.turnOff:
          // Si el que no tiene red es el móvil, no se sabe nada de la tele.
          if (silent >= 2) return _go(hasNetwork ? Screen.startingUp : Screen.lostWifi);
          // Al apagarse dice un momento que está dormida: se espera a estar seguros.
          if (asleep >= 3) return _go(Screen.onlyAsleep);
        case Screen.unplug when silent == 2:
          _until = DateTime.now().add(pace.unplugged);
          notifyListeners();
        case Screen.startingUp || Screen.stillBlack:
          if (asleep >= 3) return _go(Screen.onlyAsleep);
          if (off >= 3 || other >= 3) {
            // Si nunca ha dicho que lo tuviera bien, puede que no se haya reiniciado de verdad y siga contando lo de antes.
            if (!_isConfirmed && _unplugTries == 0) return _go(Screen.unplug);
            return _go(off >= 3 ? Screen.notSaved : Screen.wrongNumber);
          }
          if (isAwake) {
            closedSince ??= DateTime.now();
            if (DateTime.now().difference(closedSince) > pace.closed) return _go(_unplugTries < 2 ? Screen.unplug : Screen.updateTv);
            continue;
          }
          closedSince = null;
          if (!hasNetwork) return _go(Screen.lostWifi);
          if (silent % 6 == 5) {
            // Al reiniciarse puede haber cambiado de dirección.
            final moved = await _locate(_tv!.id);
            if (!isHere()) return;
            if (moved != null) await _moveTo(moved);
          }
          if (_screen == Screen.startingUp && DateTime.now().difference(start) > pace.black) return _go(Screen.stillBlack);
        case Screen.lostWifi when hasNetwork:
          // Si el router se ha reiniciado, el móvil puede tener otro número: entonces se vuelve a mirar todo. Si no, solo hay que
          // esperar a la tele, que quizá aún se está encendiendo.
          final before = _address;
          await _readAddress();
          if (!isHere()) return;
          return _address == before ? _go(Screen.startingUp) : _decide();
        default:
          break;
      }
    }
  }

  Future<void> _moveTo(TvInfo tv) async {
    _tv = tv;
    await _remember((known) => known.copyWith(host: tv.host));
    await _closeInstaller();
  }

  /// Apunta algo de la tele elegida.
  Future<void> _remember(KnownTv Function(KnownTv known) change) async {
    if (store.tv(_tv!.id) case final known?) await store.rememberTv(change(known));
  }

  /// Insiste con una tele que está atendiendo a otro. Si no se libra, reiniciarla lo arregla.
  Future<void> _waitFree() async {
    final isHere = _stay();
    final end = DateTime.now().add(pace.busy);
    while (isHere() && DateTime.now().isBefore(end)) {
      await _pause(pace.look * 3);
      if (!isHere()) return;
      if (await _call() == null && isHere()) return _install();
    }
    if (isHere()) _restartTv();
  }

  // --- 4. Instalar

  Future<void> _install() async {
    if (_screen != Screen.preparing) _go(Screen.preparing);
    final isHere = _stay();
    try {
      await phone.useWifi(true);
      final latest = await (_latest ??= source.latest());
      if (!isHere()) return;
      if (latest == null) return _fail('El instalador no lleva ninguna app dentro');
      _version = latest.version;
      final details = await _tvInstaller.readDetails();
      _tizen = details.tizen;
      _deviceId = details.id;
      if (!isHere()) return;
      if (details.tizen.isNotEmpty && compareVersions(details.tizen, latest.requiredTizen) < 0) return _go(Screen.tooOld);
      final package = _packageFor(latest);
      final installed = await _tvInstaller.installedVersion(package.appId);
      if (!isHere()) return;
      // Otro móvil puede haber puesto ya una más nueva.
      if (installed != null && compareVersions(installed, package.version) >= 0) return await _finish(package.appId, installed);
      SigningProfile? profile;
      if (!package.isSigned || _needsAccount(details.tizen) || (store.tv(_tv!.id)?.usesAccount ?? false)) {
        profile = (await _openWallet()).profileFor(details.id, DateTime.now());
        if (!isHere()) return;
        if (profile == null) return _go(Screen.account);
        // Samsung pone la fecha unos segundos por delante, y la tele va un poco por detrás. Si es mucho más, el reloj que está mal es el
        // de este móvil: que decida la tele.
        final early = profile.validFrom.add(pace.permission ~/ 2).difference(DateTime.now());
        if (early > Duration.zero && early < pace.permission * 5) return _go(Screen.waiting);
      }
      _progress = 0;
      _go(Screen.installing);
      await _copy(package, profile, details, wasThere: installed != null);
    } on TvException catch (error) {
      _lastProblem = '$error';
      if (_screen != Screen.preparing && _screen != Screen.installing) return;
      // Si es la tele la que no lo quiere, o si se corta una y otra vez sin que se haya ido, insistir no sirve de nada.
      _go(error.problem == TvProblem.refused || ++_lostTries > 2 ? Screen.trouble : Screen.lostTv);
    }
  }

  /// Hasta Tizen 6.5, que es de 2022, vale la firma que ya trae la app. Desde Tizen 7, solo la de una cuenta de Samsung.
  bool _needsAccount(String tizen) => tizen.isEmpty ? (_tv?.year ?? 2023) >= 2023 : compareVersions(tizen, '7.0') >= 0;

  /// La app con el identificador que le toca a esta tele.
  TvPackage _packageFor(TvPackage package) {
    final other = store.tv(_tv!.id)?.package ?? '';
    return other.isEmpty ? package : package.withPackage(other);
  }

  static String _appIdOf(KnownTv known) =>
      known.package.isEmpty ? TvAppSource.appId : '${known.package}.${TvAppSource.appId.split('.').last}';

  /// Copia la app en la tele y la instala. Sin [profile] va con la firma que trae.
  Future<void> _copy(TvPackage package, SigningProfile? profile, TvDetails details, {required bool wasThere}) async {
    final isHere = _stay();
    final signed = profile == null ? package.bytes : await _sign(package.bytes, profile);
    if (!isHere()) return;
    final report = await _tvInstaller.install(
      package,
      signed,
      details,
      onProgress: (progress) {
        // La tele a veces repite un tanto por ciento más bajo: hacia atrás no se va.
        if (!isHere() || progress <= _progress) return;
        _progress = progress;
        notifyListeners();
      },
    );
    if (!isHere()) return;
    // Dice que sí aunque no sea verdad: se mira si está.
    final isThere = report.failure == null && await _tvInstaller.installedVersion(package.appId) == package.version;
    _note('install: ${report.failure?.name ?? (isThere ? 'ok' : 'not there')}');
    if (!isHere()) return;
    if (isThere) {
      await _remember((known) => known.copyWith(usesAccount: profile != null));
      return _finish(package.appId, package.version);
    }
    _lastProblem = report.log.trim();
    switch (report.failure) {
      case InstallFailure.untrusted || InstallFailure.expired || InstallFailure.tooSoon when profile == null:
        // No le vale la firma que trae: con una cuenta de Samsung, sí.
        await _remember((known) => known.copyWith(usesAccount: true));
        await _install();
      case InstallFailure.untrusted when _certificateTries++ == 0:
        // El certificado de Samsung no le vale a esta tele: se pide otra vez, desde el principio.
        await store.saveWallet((await _openWallet())..forget());
        if (isHere()) _go(Screen.account);
      case InstallFailure.otherAuthor when wasThere:
        _go(Screen.oldCopy);
      case InstallFailure.blocked || InstallFailure.otherAuthor when !package.appId.startsWith(_spareId):
        // La tele se guarda el identificador para quien la firmó antes. Con otro, entra.
        await _remember((known) => known.copyWith(package: _spareId));
        await _install();
      case InstallFailure.noSpace:
        _go(Screen.noSpace);
      case InstallFailure.unverified:
        await _retryOffline(isHere);
      case InstallFailure.tooSoon when _permissionTries < 10:
        _permissionTries++;
        _go(Screen.waiting);
      case InstallFailure.tooSoon || InstallFailure.expired:
        _go(Screen.tvClock);
      case InstallFailure.needsRestart:
        await _askRestart(isHere);
      default:
        _go(Screen.trouble);
    }
  }

  /// El otro identificador de paquete, para las teles que tienen reservado el de siempre.
  static const _spareId = 'StrmPockTV';

  /// La tele no ha podido comprobar el certificado: casi siempre es que no tiene internet, pero a veces pasa sin motivo y a la
  /// segunda sale. Si aun teniendo internet no puede, hay que reiniciarla.
  Future<void> _retryOffline(bool Function() isHere) async {
    _offlineTries++;
    switch (_offlineTries) {
      case 1:
        await _pause(pace.again);
        if (isHere()) await _install();
      case 2:
        _go(Screen.tvOffline);
      default:
        _offlineTries = 1;
        await _askRestart(isHere);
    }
  }

  /// La tele atiende, pero no va a instalar nada hasta que se la reinicie.
  Future<void> _askRestart(bool Function() isHere) async {
    if (_unplugTries >= 2) return _go(Screen.trouble);
    _mustRestart = true;
    await _closeInstaller();
    if (isHere()) _go(Screen.unplug);
  }

  /// Firmar ocupa un segundo o dos: en otro isolate, para que la pantalla no se pare.
  static Future<Uint8List> _sign(Uint8List package, SigningProfile profile) => Isolate.run(() => signPackage(package, profile));

  Future<void> _finish(String appId, String installed) async {
    _version = installed;
    await _remember((known) => known.copyWith(version: installed));
    await _tvInstaller.launch(appId);
    await _closeTv();
    _permissionTries = _offlineTries = _unplugTries = _certificateTries = _lostTries = 0;
    _go(Screen.done);
    _past.clear();
  }

  Future<void> _replaceOldCopy() async {
    _go(Screen.preparing);
    final isHere = _stay();
    try {
      final isGone = await _tvInstaller.remove(_packageFor((await _latest)!).appId);
      if (!isHere()) return;
      if (isGone) return await _install();
      _deletesOwn = true;
      _go(Screen.howToDelete);
    } on TvException catch (error) {
      _lastProblem = '$error';
      if (isHere()) _go(Screen.lostTv);
    }
  }

  Future<void> _waitPermission() async {
    final isHere = _stay();
    _until = DateTime.now().add(pace.permission);
    notifyListeners();
    await _pause(pace.permission);
    if (isHere()) await _install();
  }

  /// Espera a que vuelva la tele, y sigue.
  Future<void> _watchLost() async {
    final isHere = _stay();
    await _closeInstaller();
    var tries = 0;
    while (isHere()) {
      await _pause(pace.look);
      if (!isHere()) return;
      final problem = await _call();
      if (!isHere()) return;
      if (problem == null) return _install();
      if ((await phone.connection()).networks.isEmpty && isHere()) return _go(Screen.lostWifi);
      // Se había ido de verdad.
      _lostTries = 0;
      if (++tries % 6 != 0) continue;
      final moved = await _locate(_tv!.id);
      if (!isHere()) return;
      if (moved != null) await _moveTo(moved);
      // Está, pero ya no deja instalar: puede que haya que empezar por el principio.
      if (moved != null && tries >= 12 && isHere()) return _decide();
    }
  }

  /// La persona ha acabado con la página de Samsung.
  Future<void> signedIn(SignInResult result) async {
    _note('samsung: ${result.runtimeType}');
    if (result is! SignedIn) return _go(Screen.account);
    _login = result.login;
    try {
      await _askCertificates(result.login);
    } catch (error) {
      _fail('$error');
    }
  }

  /// Pide a Samsung los certificados para esta tele. A ella no se le pregunta nada hasta tenerlos: si ahora no contestara, se perdería
  /// la entrada en la cuenta.
  Future<void> _askCertificates(SamsungLogin login) async {
    _go(Screen.preparing);
    final isHere = _stay();
    try {
      final wallet = await _openWallet();
      // Puede que la wifi no tenga internet y el móvil sí.
      await phone.useWifi(false);
      await wallet.renew(_deviceId, login, _samsung, DateTime.now());
      _login = null;
      await store.saveWallet(wallet);
      if (isHere()) await _install();
    } on SamsungException catch (error) {
      _lastProblem = '$error';
      final hasInternet = error.problem != SamsungProblem.unreachable || await _hasInternet();
      if (error.problem == SamsungProblem.refused) _login = null;
      if (!isHere()) return;
      _go(switch (error.problem) {
        SamsungProblem.unreachable when !hasInternet => Screen.phoneOffline,
        SamsungProblem.unreachable || SamsungProblem.down => Screen.samsungDown,
        SamsungProblem.tooMany => Screen.tooManyTries,
        SamsungProblem.refused => login.email.isEmpty ? Screen.noEmail : Screen.accountRefused,
      });
    }
  }

  /// Si el móvil llega a internet: para saber si el que falla es Samsung.
  static Future<bool> _hasInternet() async {
    try {
      (await Socket.connect('github.com', 443, timeout: const Duration(seconds: 5))).destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  // --- Lo que comparten todas

  void _go(Screen next, {bool isBack = false}) {
    if (_isDisposed) return;
    final from = _screen;
    _visit++;
    if (!isBack && from.turn != Turn.wait && from != next && from != Screen.leave) _past.add(from);
    // Cada parte es un punto sin vuelta atrás: lo de antes ya está hecho en la tele.
    if (next.phase != from.phase && next.phase > 1) _past.clear();
    _screen = next;
    _until = null;
    _note(next.name);
    notifyListeners();
    _keepAwake(next.phase > 0 && next != Screen.done && next != Screen.anotherDay);
    _start(_work(next, from));
  }

  /// Hace [work] sin que nadie lo espere. Si falla por algo que no se había previsto, se dice y se puede probar otra vez: la guía no se
  /// queda nunca parada en una pantalla sin botones.
  void _start(Future<void> work) {
    final isHere = _stay();
    unawaited(
      work.then(
        (_) {},
        onError: (Object error) {
          _note('failed: ${error.runtimeType}');
          if (isHere() || _screen.turn == Turn.wait) _fail('$error');
        },
      ),
    );
  }

  /// Que no se apague la pantalla del móvil: con ella apagada se corta todo. Pero si nadie hace nada en un buen rato, es que se ha ido.
  void _keepAwake(bool on) {
    _awake?.cancel();
    _awake = on ? Timer(pace.awake, () => _keepAwake(false)) : null;
    unawaited(phone.keepAwake(on).then((_) {}, onError: (_) {}));
  }

  /// Lo que hace el móvil en cada pantalla mientras se ve.
  Future<void> _work(Screen screen, Screen from) => switch (screen) {
    Screen.searching => _find(),
    Screen.noWifi || Screen.vpn || Screen.networkDenied => _waitPhone(),
    Screen.turnOnTv => _waitTv(),
    Screen.allow => _askAllow(),
    Screen.opening => _driveToSettings(),
    Screen.typing => _driveCode(enters: from == Screen.seeSettings),
    Screen.writing => _driveWindow(),
    Screen.chooseOn ||
    Screen.boxWithPhone ||
    Screen.boxByHand ||
    Screen.compare ||
    Screen.pressAccept ||
    Screen.secondNotice => _watchNumber(),
    Screen.checking => _checkNumber(),
    Screen.turnOff ||
    Screen.startingUp ||
    Screen.stillBlack ||
    Screen.onlyAsleep ||
    Screen.unplug ||
    Screen.updateTv ||
    Screen.lostWifi => _watchRestart(),
    Screen.busy => _waitFree(),
    Screen.waiting => _waitPermission(),
    Screen.lostTv => _watchLost(),
    _ => Future.value(),
  };

  void _note(String what) {
    final time = _clock.elapsed;
    _diary.add('${time.inMinutes}:${'${time.inSeconds % 60}'.padLeft(2, '0')} $what');
    if (_diary.length > 200) _diary.removeAt(0);
  }

  /// Apunta cómo está la tele, si ha cambiado.
  void _noteTv(TvInfo? tv, TvProblem? problem) {
    final state = [
      if (tv == null)
        'tv: no answer'
      else ...[
        'tv: ${tv.isAwake ? 'on' : 'standby'}',
        'mode ${tv.isDeveloperOn ? 'on' : 'off'}',
        'number ${tv.developerHost == _address ? 'ok' : 'other'}',
      ],
      'port: ${problem?.name ?? 'ready'}',
    ].join(', ');
    if (state != _lastState) _note(_lastState = state);
  }

  void _fail(String problem) {
    _lastProblem = problem;
    _go(Screen.trouble);
  }

  /// Da una función que dice si se sigue en la misma pantalla.
  bool Function() _stay() {
    final visit = _visit;
    return () => !_isDisposed && visit == _visit;
  }

  static Future<void> _pause(Duration time) => Future<void>.delayed(time);

  Future<void> _closeInstaller() async {
    final installer = _installer;
    _installer = null;
    await installer?.close();
  }

  Future<void> _closeTv() async {
    await _closeInstaller();
    final remote = _remote;
    _remote = null;
    await remote?.close();
  }

  static List<String> _partsOf(String address) {
    final parts = address.split('.');
    return parts.length == 4 ? parts : const ['0', '0', '0', '0'];
  }

  static String _reversed(String address) => address.split('.').reversed.join('.');

  @override
  void dispose() {
    _isDisposed = true;
    _awake?.cancel();
    unawaited(_closeTv());
    super.dispose();
  }
}
