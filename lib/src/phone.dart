import 'dart:io';

import 'package:flutter/services.dart';
import 'package:samsung_tv/samsung_tv.dart';

/// Lo que el móvil dice de su conexión.
class PhoneConnection {
  const PhoneConnection({this.hasVpn = false, this.isAllowed = true, required this.networks});

  final bool hasVpn;

  /// Falso si el usuario no deja a la app ver los aparatos de su casa. Pasa en iPhone, y desde Android 17.
  final bool isAllowed;

  /// Las redes de casa en las que está, también la wifi que comparta él mismo.
  final List<LocalNetwork> networks;
}

/// Lo poco que Dart no puede pedirle al móvil por su cuenta.
abstract interface class Phone {
  /// Un iPhone pregunta al usuario si la app puede ver los aparatos de su casa, no deja abrir los ajustes de la wifi, y sus apps no se
  /// pueden cerrar solas.
  bool get isIPhone;

  Future<PhoneConnection> connection();

  /// La dirección con la que [tv] ve al móvil: es el número que hay que escribir en ella.
  ///
  /// No vale `Socket.address`: en una conexión abierta por nosotros, Dart da ahí la dirección de la tele.
  Future<String?> addressFor(String tv);

  /// Manda por la wifi todo lo que se abra desde ahora, aunque el móvil prefiera los datos. Con [on] falso, vuelve a lo normal.
  Future<void> useWifi(bool on);

  Future<void> openWifi();

  /// Los ajustes de esta app: ahí están sus permisos.
  Future<void> openSettings();
  Future<void> openPage(Uri page);
  Future<void> share(String text);

  /// Que no se apague la pantalla.
  Future<void> keepAwake(bool on);

  /// La carpeta privada de la app.
  Future<Directory> folder();

  /// Si el móvil tiene una voz en [language], como «es-ES».
  Future<bool> canSpeak(String language);
  Future<void> speak(String text, String language);
  Future<void> hush();
}

/// El móvil de verdad. En Android contesta `MainActivity.kt`; en iPhone, `AppDelegate.swift`.
class DevicePhone implements Phone {
  static const _channel = MethodChannel('streampockettv/phone');

  @override
  bool get isIPhone => Platform.isIOS;

  @override
  Future<PhoneConnection> connection() async {
    final answer = await _channel.invokeMapMethod<String, Object?>('network') ?? const {};
    return PhoneConnection(
      hasVpn: answer['vpn'] == true,
      isAllowed: answer['allowed'] != false,
      networks: [
        if (answer['networks'] case final List<Object?> networks)
          for (final network in networks)
            if (network case {'address': final String address, 'prefix': final int prefix}) LocalNetwork(address, prefix: prefix),
      ],
    );
  }

  @override
  Future<String?> addressFor(String tv) => _channel.invokeMethod<String>('addressFor', tv);

  @override
  Future<void> useWifi(bool on) => _channel.invokeMethod<bool>('useWifi', on);

  @override
  Future<void> openWifi() => _channel.invokeMethod<bool>('openWifi');

  @override
  Future<void> openSettings() => _channel.invokeMethod<bool>('openSettings');

  @override
  Future<void> openPage(Uri page) => _channel.invokeMethod<bool>('openPage', '$page');

  @override
  Future<void> share(String text) => _channel.invokeMethod<bool>('share', text);

  @override
  Future<void> keepAwake(bool on) => _channel.invokeMethod<void>('keepAwake', on);

  @override
  Future<Directory> folder() async => Directory((await _channel.invokeMethod<String>('folder'))!);

  @override
  Future<bool> canSpeak(String language) async => await _channel.invokeMethod<bool>('canSpeak', language) ?? false;

  @override
  Future<void> speak(String text, String language) => _channel.invokeMethod<bool>('speak', {'text': text, 'language': language});

  @override
  Future<void> hush() => _channel.invokeMethod<void>('hush');
}
