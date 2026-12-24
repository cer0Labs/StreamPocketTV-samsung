import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'install_report.dart';
import 'package.dart';
import 'sdb.dart';
import 'tv_problem.dart';

/// Cuánto puede estar la tele sin decir nada mientras instala.
const _installPatience = Duration(minutes: 3);
const _retries = 3;

/// Con esto la tele ya ha dicho si se ha instalado o no. Del motivo de un fallo se espera la línea entera.
final _verdict = RegExp(r'install completed|(?:install|download) failed\[[^\]]*\].*[\r\n]|val\[(?:ok|fail)\]', caseSensitive: false);

/// Lo que hace falta saber de una tele para instalar en ella.
class TvDetails {
  const TvDetails({required this.id, required this.tizen, required this.folder});

  /// Su identificador (DUID), que va en el certificado de Samsung. Es un dato del usuario: ni se enseña ni se registra.
  final String id;

  /// La versión de Tizen, como `7.0`. Vacía si no la dice.
  final String tizen;

  /// Dónde deja copiar paquetes.
  final String folder;
}

/// Una tele con el modo desarrollador, lista para instalar.
class TvInstaller {
  TvInstaller(this.host, {this.port = installPort, this.patience = const Duration(seconds: 5)});

  final String host;
  final int port;

  /// Cuánto se espera a que la tele conteste, al comprobar si atiende. Las hay que tardan más de un segundo en decir que no.
  final Duration patience;
  SdbConnection? _connection;

  /// Comprueba que la tele nos atiende. Falla con el motivo. La conexión se queda abierta para lo que venga detrás: a estas teles
  /// no les gusta que se abra otra enseguida.
  Future<void> check() => _connected(patience);

  Future<TvDetails> readDetails() => _retrying((connection) async {
    final capabilities = await connection.capabilities();
    // Hay teles que antes escriben una línea de aviso («Failed open device…»): el identificador es la última que lo parece.
    final lines = const LineSplitter().convert(await connection.run('0 getduid')).map((line) => line.trim());
    final id = lines.where(RegExp(r'^[A-Za-z0-9#.:=-]{10,64}$').hasMatch).lastOrNull;
    // Una tele lenta puede contestar vacío o a medias: se vuelve a preguntar.
    if (id == null) throw const TvException(TvProblem.lost, 'sin identificador');
    return TvDetails(
      id: id,
      tizen: capabilities['platform_version'] ?? '',
      folder: capabilities['sdk_toolpath'] ?? '/home/owner/share/tmp/sdk_tools',
    );
  });

  /// La versión instalada de [appId], o nulo si no está.
  Future<String?> installedVersion(String appId) =>
      _retrying((connection) async => parseAppList(await connection.run('0 vd_applist'))[appId]);

  /// Copia [signed], que es [package] ya firmado, y lo instala. [onProgress] va de 0 a 1.
  Future<InstallReport> install(TvPackage package, Uint8List signed, TvDetails tv, {void Function(double progress)? onProgress}) async {
    final path = '${tv.folder}/${package.appId}.wgt';
    // Lo que se le ha enviado otras veces se queda en ella y acaba llenándola.
    await _emptyFolder();
    // Copiarlo es la tercera parte, más o menos.
    await _retrying((connection) => connection.push(signed, path, onProgress: (progress) => onProgress?.call(progress / 3)));
    // Instalar no se repite: si se corta a medias, no se sabe qué ha hecho.
    final connection = await _connected();
    final log = await _dropping(
      connection.run(
        '0 vd_appinstall ${package.appId} $path',
        last: _verdict,
        patience: _installPatience,
        onLine: (line) {
          if (InstallReport.percentIn(line) case final percent?) onProgress?.call((1 + percent / 50) / 3);
        },
      ),
    );
    await _emptyFolder();
    return InstallReport(log);
  }

  /// Vacía la carpeta de paquetes. Si no se puede, no pasa nada.
  Future<void> _emptyFolder() => _retrying((connection) => connection.run('0 rmfile')).then((_) {}, onError: (_) {});

  /// Quita la app, con sus datos. Falso si sigue ahí: la tele dice que sí aunque no lo haga, así que se mira.
  Future<bool> remove(String appId) async {
    await _retrying((connection) => connection.run('0 vd_appuninstall $appId', patience: const Duration(seconds: 60)));
    return await installedVersion(appId) == null;
  }

  /// Abre la app en la tele. Si no lo consigue no pasa nada: ya está instalada.
  Future<void> launch(String appId) => _retrying((connection) => connection.run('0 was_execute $appId')).then((_) {}, onError: (_) {});

  /// Suelta la tele.
  Future<void> close() async {
    final connection = _connection;
    _connection = null;
    await connection?.close();
  }

  Future<SdbConnection> _connected([Duration timeout = const Duration(seconds: 10)]) async {
    final open = _connection;
    if (open != null && !open.isOver) return open;
    return _connection = await SdbConnection.open(host, port: port, timeout: timeout);
  }

  Future<T> _dropping<T>(Future<T> work) async {
    try {
      return await work;
    } on TvException {
      await close();
      rethrow;
    }
  }

  /// Hace [work] con una conexión, y lo repite con otra si se corta: estas teles cierran a veces una recién abierta.
  Future<T> _retrying<T>(Future<T> Function(SdbConnection connection) work) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await _dropping(_connected().then(work));
      } on TvException catch (error) {
        const passing = {TvProblem.lost, TvProblem.rejected, TvProblem.silent};
        if (attempt == _retries || !passing.contains(error.problem)) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
      }
    }
  }
}
