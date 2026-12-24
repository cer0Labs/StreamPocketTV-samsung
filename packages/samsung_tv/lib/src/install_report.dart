/// Por qué la tele no ha instalado la app.
enum InstallFailure {
  /// No tiene sitio.
  noSpace,

  /// Ya la tiene, firmada con otro certificado: hay que quitarla antes.
  otherAuthor,

  /// No le vale el certificado: esta tele solo admite los de una cuenta de Samsung, o el que lleva no es para ella.
  untrusted,

  /// No ha podido comprobar el certificado. Lo hace por internet: suele ser que no tiene.
  unverified,

  /// Para ella el certificado aún no vale: tiene el reloj atrasado, o el certificado es de hace un momento.
  tooSoon,

  /// Para ella ya ha caducado.
  expired,

  /// No ha podido abrir el paquete. Se arregla reiniciándola.
  needsRestart,

  /// Tiene el identificador de la app reservado para quien la firmó antes, aunque ya no esté. Con otro identificador sí entra.
  blocked,

  /// Otra cosa: el paquete está mal, o es algo que no se conoce.
  other,
}

/// Lo que ha contestado la tele al instalar. Dice «hecho» aunque no lo haya hecho: hay que leer el texto. Los ejemplos reales
/// están en los tests.
class InstallReport {
  const InstallReport(this.log);

  final String log;

  /// Por qué ha fallado, o nulo si no dice que haya fallado.
  InstallFailure? get failure {
    if (_has('download failed[116]')) return InstallFailure.noSpace;
    if (!_has('install failed[') && !_has('val[fail]')) return null;
    if (_failedWith(12) || _failedWith(11)) return _certificateFailure;
    if (_failedWith(22)) return InstallFailure.blocked;
    if (_failedWith(4)) return InstallFailure.needsRestart;
    // Un 118 a secas es un choque con la copia que ya hay.
    if (_has('install failed[118]')) return InstallFailure.otherAuthor;
    return InstallFailure.other;
  }

  InstallFailure get _certificateFailure {
    if (!_has('Check certificate error') || _has('same id and different certificate')) return InstallFailure.otherAuthor;
    if (_has('Invalid format of certificate')) return InstallFailure.unverified;
    if (_has('not valid yet')) return InstallFailure.tooSoon;
    if (_has('expired')) return InstallFailure.expired;
    // Por la cadena, por la firma, por la tele que nombra o por algo que no se conoce.
    return InstallFailure.untrusted;
  }

  /// El código 118 con su detalle, que unas teles escriben `[118, -12]` y otras `[118012]`.
  bool _failedWith(int code) => _has('install failed[118, -$code]') || _has('install failed[1180${code.toString().padLeft(2, '0')}]');

  bool _has(String text) => log.toLowerCase().contains(text.toLowerCase());

  /// Por dónde va, de 0 a 100, si [line] lo dice.
  static int? percentIn(String line) {
    final match = RegExp(r'installing\[(\d{1,3})\]', caseSensitive: false).firstMatch(line);
    return match == null ? null : int.parse(match.group(1)!).clamp(0, 100);
  }
}

/// Las apps instaladas y su versión, por su identificador, según el listado de la tele (`vd_applist`).
Map<String, String> parseAppList(String listing) {
  final apps = <String, String>{};
  String? id;
  String? version;
  void finish() {
    if (id != null && id!.isNotEmpty) apps.putIfAbsent(id!, () => version ?? '');
    id = version = null;
  }

  final field = RegExp(r'^\s*-{3,}\s*([^\s=]+)\s*=\s*(.*?)\s*-{3,}\s*$');
  for (final line in listing.split(RegExp(r'[\r\n]+'))) {
    final match = field.firstMatch(line);
    if (match == null) {
      // Cada app acaba con una raya entera.
      if (line.contains('----')) finish();
      continue;
    }
    switch (match.group(1)) {
      case 'app_tizen_id':
        id = match.group(2);
      case 'app_version':
        version = match.group(2);
    }
  }
  finish();
  return apps;
}
