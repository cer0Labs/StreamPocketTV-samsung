/// A quién le toca hacer algo.
enum Turn {
  /// A la persona, en la tele.
  tv,

  /// A la persona, en el móvil.
  phone,

  /// Al móvil: solo hay que esperar.
  wait,
}

/// Todas las pantallas de la guía. Los textos de cada una están en `assets/texts`, con el mismo nombre.
enum Screen {
  welcome(Turn.phone, 0),
  resume(Turn.phone, 0),

  /// Solo en un iPhone, que no deja cerrar la app: ya se puede salir.
  leave(Turn.phone, 0),

  // 1. Encontrar la tele.
  /// Solo en un iPhone, la primera vez: avisa de lo que va a preguntar el móvil.
  askNetwork(Turn.phone, 1),
  searching(Turn.wait, 1),
  found(Turn.phone, 1),
  several(Turn.phone, 1),
  noWifi(Turn.phone, 1),
  notFoundOn(Turn.tv, 1),
  notFoundWifi(Turn.phone, 1),
  notFoundRestart(Turn.tv, 1),
  vpn(Turn.phone, 1),
  networkDenied(Turn.phone, 1),
  tooOld(Turn.phone, 1),

  // 2. Preparar la tele. Primero, que deje al móvil hacer de mando.
  allow(Turn.tv, 2),
  allowAgain(Turn.phone, 2),
  allowDenied(Turn.phone, 2),
  // Llegar a los ajustes de las apps: lo hace el móvil, o la persona con su mando.
  opening(Turn.wait, 2),
  seeSettings(Turn.tv, 2),
  pressHome(Turn.tv, 2),
  whichHome(Turn.tv, 2),
  chooseApps(Turn.tv, 2),
  chooseSettings(Turn.tv, 2),
  // Escribir 1 2 3 4 5.
  typing(Turn.wait, 2),
  showNumbers(Turn.tv, 2),
  typeCode(Turn.tv, 2),
  window(Turn.tv, 2),
  otherWay(Turn.phone, 2),
  noWindow(Turn.tv, 2),
  // Rellenar la ventana.
  writing(Turn.wait, 2),
  chooseOn(Turn.tv, 2),
  boxWithPhone(Turn.tv, 2),
  boxByHand(Turn.tv, 2),
  compare(Turn.tv, 2),
  pressAccept(Turn.tv, 2),
  checking(Turn.wait, 2),
  secondNotice(Turn.tv, 2),
  wrongNumber(Turn.phone, 2),
  notSaved(Turn.phone, 2),
  halfDone(Turn.phone, 2),

  // 3. Apagar y encender.
  turnOff(Turn.tv, 3),
  startingUp(Turn.wait, 3),
  stillBlack(Turn.tv, 3),
  onlyAsleep(Turn.tv, 3),
  unplug(Turn.tv, 3),
  updateTv(Turn.tv, 3),
  busy(Turn.wait, 3),
  lostWifi(Turn.phone, 3),

  // 4. Instalar.
  preparing(Turn.wait, 4),
  account(Turn.phone, 4),
  noAccount(Turn.phone, 4),
  noEmail(Turn.phone, 4),
  accountRefused(Turn.phone, 4),
  tooManyTries(Turn.phone, 4),
  samsungDown(Turn.phone, 4),
  waiting(Turn.wait, 4),
  installing(Turn.wait, 4),
  done(Turn.phone, 4),
  anotherDay(Turn.tv, 4),

  // Lo que puede fallar al instalar.
  lostTv(Turn.tv, 4),
  phoneOffline(Turn.phone, 4),
  tvOffline(Turn.tv, 4),
  tvClock(Turn.tv, 4),
  noSpace(Turn.tv, 4),
  oldCopy(Turn.phone, 4),
  howToDelete(Turn.tv, 4),
  trouble(Turn.phone, 4),

  // Al volver otro día.
  looking(Turn.wait, 0),
  upToDate(Turn.phone, 0),
  newVersion(Turn.phone, 0),
  turnOnTv(Turn.tv, 0),
  numberChanged(Turn.phone, 0),
  appGone(Turn.phone, 0);

  const Screen(this.turn, this.phase);

  /// A quién le toca.
  final Turn turn;

  /// En cuál de los cuatro pasos está. Con 0, en ninguno.
  final int phase;
}
