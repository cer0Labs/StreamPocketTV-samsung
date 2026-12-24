import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'tv_problem.dart';

/// El puerto por el que una tele con el modo desarrollador acepta apps.
const installPort = 26101;

const _connect = 0x4e584e43;
const _open = 0x4e45504f;
const _okay = 0x59414b4f;
const _close = 0x45534c43;
const _write = 0x45545257;

const _version = 0x01000000;

/// Lo más que se manda en cada trozo. La tele puede pedir menos.
const _maxData = 4096;

/// Lo que mide cada parte de un fichero al enviarlo.
const _filePart = 64 * 1024;

const _patience = Duration(seconds: 10);
const _transferPatience = Duration(seconds: 30);

/// Los números con los que cada sistema dice «ahí no escucha nadie»: Android, iOS y Windows.
const _connectionRefused = {111, 61, 10061, 1225};

/// Una conexión con el servicio de instalación de la tele (`sdbd`). Habla el protocolo de `adb`, con otras palabras: por una
/// sola conexión van varios canales, cada uno con una orden, y a cada trozo que se manda hay que esperar un «vale».
class SdbConnection {
  SdbConnection._(this._socket) {
    _hello.future.ignore();
    _subscription = _socket.listen(_receive, onError: (Object error) => _end('$error'), onDone: () => _end('la tele ha cerrado'));
    // Un fallo al escribir llega también por aquí; el que cuenta es el de la lectura.
    _socket.done.ignore();
  }

  /// Conecta con la tele de [host]. Si la tele no quiere, falla enseguida.
  static Future<SdbConnection> open(String host, {int port = installPort, Duration timeout = _patience}) async {
    final Socket socket;
    try {
      socket = await Socket.connect(host, port, timeout: timeout);
    } on Exception catch (error) {
      // Casi siempre es una SocketException, pero si la tele cuelga en el peor momento llega el fallo del sistema tal cual.
      final code = error is SocketException ? error.osError?.errorCode : (error is OSError ? error.errorCode : null);
      throw TvException(_connectionRefused.contains(code) ? TvProblem.notListening : TvProblem.unreachable, '$error');
    }
    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
    } on OSError {
      // En un iPhone falla si la tele acaba de colgar. Al leer se verá.
    }
    final connection = SdbConnection._(socket);
    try {
      connection._send(_connect, _version, _maxData, utf8.encode('host::sdb-net-client'));
      await connection._hello.future.timeout(timeout, onTimeout: () => throw const TvException(TvProblem.silent, 'no saluda'));
      return connection;
    } catch (_) {
      await connection.close();
      rethrow;
    }
  }

  final Socket _socket;
  late final StreamSubscription<Uint8List> _subscription;
  final _hello = Completer<void>();
  final _channels = <int, _Channel>{};
  Uint8List _unread = Uint8List(0);
  int _lastId = 0;
  int _pieceSize = _maxData;
  bool _isOver = false;

  /// Si ya no se puede usar.
  bool get isOver => _isOver;

  /// Lo que la tele dice de sí misma: `platform_version`, `sdk_toolpath`…
  Future<Map<String, String>> capabilities() async {
    final channel = await _openChannel('capability:');
    final bytes = BytesBuilder(copy: false);
    await for (final piece in channel.pieces(_patience)) {
      bytes.add(piece);
    }
    if (bytes.length < 2) return const {};
    // Los dos primeros bytes son la longitud.
    final text = utf8.decode(Uint8List.sublistView(bytes.takeBytes(), 2), allowMalformed: true);
    return {
      for (final line in const LineSplitter().convert(text))
        if (line.indexOf(':') case final at when at > 0) line.substring(0, at).trim(): line.substring(at + 1).trim(),
    };
  }

  /// Da una orden y devuelve todo lo que contesta. [onLine] recibe cada línea según llega. Si la tele pasa [patience] sin decir
  /// nada, se da por perdida. En cuanto sale [last] no se espera más: hay teles que ya no cierran, o que cortan sin despedirse.
  Future<String> run(String command, {void Function(String line)? onLine, RegExp? last, Duration patience = _patience}) async {
    final channel = await _openChannel('shell:$command');
    final answer = StringBuffer();
    var line = '';
    try {
      await for (final piece in const Utf8Decoder(allowMalformed: true).bind(channel.pieces(patience))) {
        answer.write(piece);
        final parts = '$line$piece'.split(RegExp(r'[\r\n]+'));
        line = parts.removeLast();
        if (onLine != null) parts.where((part) => part.isNotEmpty).forEach(onLine);
        if (last != null && last.hasMatch('$answer')) break;
      }
    } on TvException {
      if (last == null || !last.hasMatch('$answer\n')) rethrow;
    }
    if (line.isNotEmpty) onLine?.call(line);
    _closeChannel(channel);
    return answer.toString();
  }

  /// Copia [content] en la tele, en [path]. [onProgress] va de 0 a 1.
  Future<void> push(Uint8List content, String path, {void Function(double progress)? onProgress}) async {
    final channel = await _openChannel('sync:');
    final answer = _AnswerReader(channel.pieces(_transferPatience));
    try {
      await _transmit(channel, _syncPart('SEND', utf8.encode(path)));
      for (var at = 0; at < content.length; at += _filePart) {
        final end = min(at + _filePart, content.length);
        await _transmit(channel, _syncPart('DATA', Uint8List.sublistView(content, at, end)));
        onProgress?.call(end / content.length);
      }
      final now = ByteData(4)..setUint32(0, DateTime.now().millisecondsSinceEpoch ~/ 1000, Endian.little);
      await _transmit(channel, _syncPart('DONE', now.buffer.asUint8List()));
    } on TvException {
      // Si la tele ha dejado dicho por qué no lo quiere, eso es lo que importa.
      final refusal = await answer.next().then((value) => value, onError: (_) => null);
      if (refusal != null && refusal.$1 == 'FAIL') throw TvException(TvProblem.refused, refusal.$2);
      rethrow;
    }
    final (kind, text) = await answer.next() ?? (throw const TvException(TvProblem.lost, 'sin respuesta al enviar'));
    await answer.stop();
    _closeChannel(channel);
    if (kind != 'OKAY') throw TvException(TvProblem.refused, text);
  }

  /// Corta la conexión.
  Future<void> close() async {
    _end('cerrada');
    await _subscription.cancel();
    _socket.destroy();
  }

  Future<_Channel> _openChannel(String service) async {
    if (_isOver) throw const TvException(TvProblem.lost, 'la conexión ya estaba cerrada');
    final channel = _Channel(++_lastId);
    _channels[channel.id] = channel;
    _send(_open, channel.id, 0, utf8.encode('$service\x00'));
    try {
      await channel.opened.future.timeout(_patience, onTimeout: () => throw TvException(TvProblem.silent, 'no abre $service'));
      return channel;
    } catch (_) {
      _channels.remove(channel.id);
      rethrow;
    }
  }

  /// Manda [bytes] por [channel], trozo a trozo y esperando el «vale» de cada uno.
  Future<void> _transmit(_Channel channel, Uint8List bytes) async {
    for (var at = 0; at < bytes.length; at += _pieceSize) {
      if (channel.isClosed) throw const TvException(TvProblem.lost, 'la tele ha cerrado el canal');
      final accepted = channel.accepted = Completer<void>()..future.ignore();
      _send(_write, channel.id, channel.remoteId, Uint8List.sublistView(bytes, at, min(at + _pieceSize, bytes.length)));
      await accepted.future.timeout(_transferPatience, onTimeout: () => throw const TvException(TvProblem.silent, 'no acepta más datos'));
    }
  }

  void _closeChannel(_Channel channel) {
    if (_channels.remove(channel.id) != null && !_isOver) _send(_close, channel.id, channel.remoteId);
    channel.end();
  }

  void _send(int command, int first, int second, [List<int> payload = const []]) {
    if (_isOver) return;
    final frame = Uint8List(24 + payload.length)..setAll(24, payload);
    ByteData.sublistView(frame)
      ..setUint32(0, command, Endian.little)
      ..setUint32(4, first, Endian.little)
      ..setUint32(8, second, Endian.little)
      ..setUint32(12, payload.length, Endian.little)
      ..setUint32(16, payload.fold(0, (sum, byte) => sum + byte), Endian.little)
      ..setUint32(20, command ^ 0xffffffff, Endian.little);
    _socket.add(frame);
  }

  void _receive(Uint8List data) {
    _unread = _unread.isEmpty ? data : Uint8List.fromList([..._unread, ...data]);
    var at = 0;
    while (_unread.length - at >= 24) {
      final header = ByteData.sublistView(_unread, at, at + 24);
      final command = header.getUint32(0, Endian.little);
      final length = header.getUint32(12, Endian.little);
      if (header.getUint32(20, Endian.little) != command ^ 0xffffffff) return _end('mensaje sin sentido');
      if (_unread.length - at - 24 < length) break;
      final payload = Uint8List.fromList(Uint8List.sublistView(_unread, at + 24, at + 24 + length));
      at += 24 + length;
      _handle(command, header.getUint32(4, Endian.little), header.getUint32(8, Endian.little), payload);
      if (_isOver) return;
    }
    if (at > 0) _unread = Uint8List.fromList(Uint8List.sublistView(_unread, at));
  }

  /// En todos los mensajes de un canal, primero va el número que le da la tele y luego el nuestro.
  void _handle(int command, int remoteId, int localId, Uint8List payload) {
    if (command == _connect) {
      // El segundo número es lo más que admite en cada trozo.
      if (localId > 0) _pieceSize = min(_maxData, localId);
      if (!_hello.isCompleted) _hello.complete();
      return;
    }
    if (!_hello.isCompleted) return _end('pide una clave que no tenemos');
    final channel = _channels[localId];
    switch (command) {
      case _okay when channel != null:
        channel.remoteId = remoteId;
        if (!channel.opened.isCompleted) {
          channel.opened.complete();
        } else if (channel.accepted case final accepted? when !accepted.isCompleted) {
          accepted.complete();
        }
      case _write when channel != null:
        channel.add(payload);
        _send(_okay, localId, remoteId);
      case _close:
        _channels.remove(localId);
        channel?.end();
        _send(_close, localId, remoteId);
      case _write || _open:
        _send(_close, localId, remoteId);
    }
  }

  void _end(String reason) {
    if (_isOver) return;
    _isOver = true;
    if (!_hello.isCompleted) _hello.completeError(TvException(TvProblem.rejected, reason));
    for (final channel in _channels.values.toList()) {
      channel.end(TvException(TvProblem.lost, reason));
    }
    _channels.clear();
    _socket.destroy();
  }
}

/// Una parte de una copia de ficheros: qué es, cuánto mide y su contenido.
Uint8List _syncPart(String kind, List<int> content) => Uint8List(8 + content.length)
  ..setAll(0, ascii.encode(kind))
  ..setAll(4, (ByteData(4)..setUint32(0, content.length, Endian.little)).buffer.asUint8List())
  ..setAll(8, content);

class _Channel {
  _Channel(this.id) {
    opened.future.ignore();
  }

  final int id;
  int remoteId = 0;
  final opened = Completer<void>();

  /// El «vale» que se espera a lo último que se ha mandado.
  Completer<void>? accepted;
  final _received = StreamController<Uint8List>();
  bool isClosed = false;

  /// Lo que manda la tele, hasta que cierra. Falla si pasa [patience] sin mandar nada.
  Stream<Uint8List> pieces(Duration patience) =>
      _received.stream.timeout(patience, onTimeout: (sink) => sink.addError(const TvException(TvProblem.silent, 'no contesta')));

  void add(Uint8List piece) {
    if (!isClosed) _received.add(piece);
  }

  void end([TvException? failure]) {
    if (isClosed) return;
    isClosed = true;
    final error = failure ?? const TvException(TvProblem.lost, 'la tele ha cerrado el canal');
    if (!opened.isCompleted) opened.completeError(error);
    if (accepted case final accepted? when !accepted.isCompleted) accepted.completeError(error);
    if (failure != null) _received.addError(failure);
    unawaited(_received.close());
  }
}

/// Lee las contestaciones a una copia de ficheros: cuatro letras, una longitud y un texto.
class _AnswerReader {
  _AnswerReader(Stream<Uint8List> pieces) : _pieces = StreamIterator(pieces);

  final StreamIterator<Uint8List> _pieces;
  final _bytes = <int>[];

  /// La siguiente, o nulo si la tele ha cerrado sin decir nada.
  Future<(String, String)?> next() async {
    while (true) {
      if (_bytes.length >= 8) {
        final length = _bytes[4] | _bytes[5] << 8 | _bytes[6] << 16 | _bytes[7] << 24;
        if (_bytes.length >= 8 + length) {
          final answer = (
            ascii.decode(_bytes.sublist(0, 4), allowInvalid: true),
            utf8.decode(_bytes.sublist(8, 8 + length), allowMalformed: true),
          );
          _bytes.removeRange(0, 8 + length);
          return answer;
        }
      }
      if (!await _pieces.moveNext()) return null;
      _bytes.addAll(_pieces.current);
    }
  }

  Future<void> stop() => _pieces.cancel();
}
