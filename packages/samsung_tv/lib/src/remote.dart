import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// El puerto por el que la tele admite un móvil como mando.
const remotePort = 8002;

/// Las teclas que hacen falta.
abstract final class RemoteKey {
  static const home = 'KEY_HOME';
  static const enter = 'KEY_ENTER';
  static const up = 'KEY_UP';
  static const down = 'KEY_DOWN';
  static const left = 'KEY_LEFT';
  static const right = 'KEY_RIGHT';

  /// Las de los números de [text], como «12345».
  static List<String> digits(String text) => [for (final digit in text.split('')) 'KEY_$digit'];
}

/// Cómo ha acabado una conexión con el mando.
enum RemoteAnswer {
  accepted,

  /// En la tele han dicho que no, ahora u otro día. No vuelve a preguntar.
  denied,

  /// La tele ha preguntado y nadie ha contestado.
  ignored,

  /// La tele no admite mandos por la red, no contesta, o ni siquiera ha preguntado.
  unavailable,
}

/// El móvil como mando de la tele. La primera vez, la tele pregunta en pantalla si lo permite; luego da un pase, y con él no suele
/// volver a preguntar.
class TvRemote {
  TvRemote(this.host, {this.pass = '', this.port = remotePort});

  /// Como sale el móvil en la pregunta de la tele. Con este nombre guarda ella el permiso: si se cambia, vuelve a preguntar.
  static const name = 'StreamPocket TV';

  /// Lo que tarda como mínimo en rendirse una tele que ha preguntado de verdad. Las que contestan antes no han enseñado nada.
  static const _shortestQuestion = Duration(seconds: 5);

  final String host;
  final int port;

  /// El pase que dio la tele. Vacío si aún no lo ha dado.
  String pass;
  WebSocket? _socket;

  bool get isConnected => _socket?.readyState == WebSocket.open;

  /// Conecta, y espera hasta [patience] a que alguien lo permita en la tele. Si el pase ya no vale, pide otro.
  Future<RemoteAnswer> connect({Duration patience = const Duration(seconds: 60)}) async {
    if (isConnected) return RemoteAnswer.accepted;
    final answer = await _connect(patience);
    if (answer != RemoteAnswer.denied || pass.isEmpty) return answer;
    pass = '';
    return _connect(patience);
  }

  /// Si se ha cortado, vuelve a entrar con el pase, sin que la tele pregunte nada. Sin pase no hace nada.
  Future<void> reconnect() async {
    if (!isConnected && pass.isNotEmpty) await _connect(const Duration(seconds: 5));
  }

  Future<RemoteAnswer> _connect(Duration patience) async {
    // La tele usa un certificado hecho por ella misma. Se acepta solo el suyo, y solo aquí: por aquí no va ningún dato del usuario.
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..badCertificateCallback = (_, certificateHost, certificatePort) => certificateHost == host && certificatePort == port;
    final address = Uri(
      scheme: 'wss',
      host: host,
      port: port,
      path: '/api/v2/channels/samsung.remote.control',
      queryParameters: {'name': base64.encode(utf8.encode(name)), if (pass.isNotEmpty) 'token': pass},
    );
    final WebSocket socket;
    try {
      // Sin `pingInterval`: estas teles no contestan a los avisos, y Dart cortaría.
      socket = await WebSocket.connect('$address', customClient: client).timeout(const Duration(seconds: 10));
    } on Exception {
      return RemoteAnswer.unavailable;
    } finally {
      client.close();
    }
    final asked = Stopwatch()..start();
    final answer = Completer<RemoteAnswer>();
    void finish(RemoteAnswer result) {
      if (!answer.isCompleted) answer.complete(result);
    }

    socket.listen(
      (Object? message) {
        final Object? json;
        try {
          json = jsonDecode('$message');
        } on FormatException {
          return;
        }
        if (json is! Map<String, Object?>) return;
        // Antes de aceptar puede mandar otras cosas: no cuentan.
        switch (json['event']) {
          case 'ms.channel.connect':
            // Si no trae pase, sigue valiendo el que había.
            if (json['data'] case {'token': final Object token} when '$token'.isNotEmpty) pass = '$token';
            finish(RemoteAnswer.accepted);
          case 'ms.channel.unauthorized':
            finish(RemoteAnswer.denied);
          case 'ms.channel.timeOut':
            finish(asked.elapsed < _shortestQuestion ? RemoteAnswer.unavailable : RemoteAnswer.ignored);
          case 'ms.error' when answer.isCompleted:
            // Ha dicho que sí al móvil, pero no le deja pulsar nada: el pase no sirve.
            pass = '';
            unawaited(close());
        }
      },
      // Si se corta después de un rato, la tele sí que había preguntado: habrán estado en otra app, por ejemplo.
      onError: (_) => finish(asked.elapsed < _shortestQuestion ? RemoteAnswer.unavailable : RemoteAnswer.ignored),
      onDone: () => finish(asked.elapsed < _shortestQuestion ? RemoteAnswer.unavailable : RemoteAnswer.ignored),
    );
    final result = await answer.future.timeout(patience, onTimeout: () => RemoteAnswer.ignored);
    if (result == RemoteAnswer.accepted) {
      _socket = socket;
    } else {
      unawaited(_hangUp(socket));
    }
    return result;
  }

  /// Pulsa [keys], una detrás de otra y sin prisa: si van muy seguidas, la tele se salta alguna. Falso si se ha cortado; que sea
  /// verdadero no quiere decir que haya servido de algo, porque la tele no lo dice. Con [isHeld] manda por separado apretar y
  /// soltar, que hay teles que lo prefieren.
  Future<bool> press(Iterable<String> keys, {Duration pause = const Duration(milliseconds: 300), bool isHeld = false}) async {
    await reconnect();
    for (final key in keys) {
      if (isHeld) {
        if (!_send(key, 'Press')) return false;
        await Future<void>.delayed(const Duration(milliseconds: 90));
        if (!_send(key, 'Release')) return false;
      } else if (!_send(key, 'Click')) {
        return false;
      }
      await Future<void>.delayed(pause);
    }
    return isConnected;
  }

  Future<void> close() async {
    final socket = _socket;
    _socket = null;
    if (socket != null) await _hangUp(socket);
  }

  /// Se despide bien: a una tele a la que se le corta sin más le sienta mal la siguiente conexión.
  static Future<void> _hangUp(WebSocket socket) async {
    try {
      await socket.close(WebSocketStatus.normalClosure).timeout(const Duration(seconds: 2));
    } on Exception {
      // Ya no está.
    }
  }

  bool _send(String key, String action) {
    if (!isConnected) return false;
    _socket!.add(
      jsonEncode({
        'method': 'ms.remote.control',
        'params': {'Cmd': action, 'DataOfCmd': key, 'Option': 'false', 'TypeOfRemote': 'SendRemoteKey'},
      }),
    );
    return true;
  }
}
