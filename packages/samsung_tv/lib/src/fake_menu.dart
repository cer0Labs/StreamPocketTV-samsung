/// Dónde está la tele de mentira.
enum FakePlace {
  /// Viendo un canal.
  channel,

  /// El menú de inicio, con las tres palabras del centro.
  home,

  /// La página de las apps, en alguna de sus filas.
  apps,

  /// Los ajustes de las apps: una fila de apps grandes.
  settings,

  /// La ventana del modo desarrollador.
  window,

  /// El aviso que sale después.
  notice,
}

/// Lo que se ve en una tele Samsung de 2022 a 2025 al día y cómo responde al mando, según las grabaciones que hay de teles de verdad.
class FakeMenu {
  FakeMenu({required this.onAccept});

  /// Lo que pasa al aceptar la ventana: el modo y las cuatro casillas.
  final void Function(bool isOn, List<String> boxes) onAccept;

  /// Cuántas palabras hay en el centro. En algunas teles no está «Directo».
  int words = 3;

  /// Cuántas filas tiene la página de las apps, contando la de los ajustes y el círculo del final.
  int rows = 12;

  /// Si admite que un móvil escriba los números, y si salta sola a la casilla siguiente al escribir tres.
  bool takesPhoneDigits = true;
  bool jumps = false;

  FakePlace place = FakePlace.channel;
  int word = 0;
  int row = 0;
  bool isOn = false;
  List<String> boxes = ['0', '0', '0', '0'];

  /// En la ventana: `on`, `off`, `0` a `3`, `ok` o `cancel`.
  String focus = 'on';
  String _typed = '';
  bool _isNewBox = true;

  /// Si está iluminado el dibujo de los ajustes de las apps.
  bool get isSettingsLit => place == FakePlace.apps && row == rows - 2;

  /// Vuelve a ver un canal, como al encenderla.
  void reset() {
    place = FakePlace.channel;
    word = row = 0;
  }

  /// Pulsa [key], con el mando o, si [isPhone], desde el móvil.
  void press(String key, {bool isPhone = false}) {
    if (isPhone && !takesPhoneDigits && key.contains(RegExp(r'\d$'))) return;
    if (key == 'KEY_HOME') {
      // Con el menú ya abierto, lo cierra.
      place = place == FakePlace.home ? FakePlace.channel : FakePlace.home;
      word = row = 0;
      return;
    }
    final digit = RegExp(r'^KEY_(\d)$').firstMatch(key)?.group(1);
    switch (place) {
      case FakePlace.channel:
        break;
      case FakePlace.home || FakePlace.apps:
        _move(key);
      case FakePlace.settings:
        _typed = digit == null ? '' : '$_typed$digit';
        if (_typed.endsWith('12345')) _openWindow();
      case FakePlace.window:
        digit == null ? _moveInWindow(key) : _type(digit);
      case FakePlace.notice:
        if (key == 'KEY_ENTER') place = FakePlace.settings;
    }
  }

  void _move(String key) {
    switch (key) {
      case 'KEY_RIGHT' when row == 0 && word < words - 1:
        word++;
      case 'KEY_LEFT' when row == 0 && word > 0:
        word--;
      case 'KEY_DOWN' when row < rows - 1:
        row++;
        place = word == words - 1 ? FakePlace.apps : FakePlace.home;
      case 'KEY_UP' when row > 0:
        row--;
        if (row == 0) place = FakePlace.home;
      case 'KEY_ENTER' when isSettingsLit:
        place = FakePlace.settings;
        _typed = '';
    }
  }

  void _openWindow() {
    place = FakePlace.window;
    focus = 'on';
    _typed = '';
  }

  void _moveInWindow(String key) {
    final box = int.tryParse(focus);
    final next = switch (key) {
      'KEY_ENTER' => _choose(),
      // Desde «On» se cae en la tercera casilla, la que tiene justo debajo.
      'KEY_DOWN' when box == null => focus == 'on' ? '2' : (focus == 'off' ? '3' : focus),
      'KEY_DOWN' => box! == 1 ? 'ok' : (box == 0 ? 'ok' : 'cancel'),
      'KEY_UP' when box != null => 'on',
      'KEY_UP' when focus == 'ok' => '1',
      'KEY_UP' when focus == 'cancel' => '2',
      'KEY_RIGHT' when box != null => '${box < 3 ? box + 1 : 3}',
      'KEY_LEFT' when box != null => '${box > 0 ? box - 1 : 0}',
      'KEY_RIGHT' => const {'on': 'off', 'ok': 'cancel'}[focus] ?? focus,
      'KEY_LEFT' => const {'off': 'on', 'cancel': 'ok'}[focus] ?? focus,
      _ => focus,
    };
    if (next != focus) _isNewBox = true;
    focus = next;
  }

  String _choose() {
    switch (focus) {
      case 'on':
        isOn = true;
      case 'off':
        isOn = false;
      case 'ok':
        place = FakePlace.notice;
        onAccept(isOn, List.of(boxes));
      case 'cancel':
        place = FakePlace.settings;
    }
    return focus;
  }

  /// La primera cifra borra lo que hubiera en la casilla.
  void _type(String digit) {
    final box = int.tryParse(focus);
    if (box == null) return;
    boxes[box] = _isNewBox ? digit : '${boxes[box]}$digit';
    _isNewBox = false;
    if (!jumps || boxes[box].length < 3 || box == 3) return;
    focus = '${box + 1}';
    _isNewBox = true;
  }
}
