import 'package:flutter/foundation.dart';

import 'phone.dart';

/// La voz que lee las pantallas. Se enciende una vez y lee también las siguientes, hasta que se apaga: quien está mirando la tele no
/// tiene que volver a tocar el móvil.
class Voice extends ChangeNotifier {
  Voice(this._phone);

  final Phone _phone;
  String _language = '';

  /// Si el móvil tiene voz en el idioma de la app. Sin ella no se enseña el botón.
  bool get isAvailable => _isAvailable;
  bool _isAvailable = false;

  bool get isOn => _isOn;
  bool _isOn = false;

  /// Mira si hay voz en [language], como «es-ES».
  Future<void> prepare(String language) async {
    _language = language;
    _isAvailable = await _phone.canSpeak(language).then((can) => can, onError: (_) => false);
    notifyListeners();
  }

  /// La enciende y lee [text], o la apaga.
  void toggle(String text) {
    _isOn = !_isOn;
    notifyListeners();
    _isOn ? read(text) : _phone.hush().ignore();
  }

  /// Lee [text], si está encendida.
  void read(String text) {
    if (_isOn && text.isNotEmpty) _phone.speak(text, _language).ignore();
  }
}
