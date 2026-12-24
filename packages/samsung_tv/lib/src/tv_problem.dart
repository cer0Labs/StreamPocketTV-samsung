/// Por qué no se ha podido hablar con la tele.
enum TvProblem {
  /// No contesta nadie en esa dirección: está apagada, sin red o en otra red.
  unreachable,

  /// La tele está, pero no escucha: le falta el modo desarrollador o reiniciarse.
  notListening,

  /// Corta nada más conectar: solo atiende a la dirección que se escribió en ella, y es otra.
  rejected,

  /// Se ha cortado a medias.
  lost,

  /// Ha dejado de contestar.
  silent,

  /// Contesta que no.
  refused,
}

/// Un fallo hablando con la tele. [detail] es para el registro, no para enseñarlo.
class TvException implements Exception {
  const TvException(this.problem, [this.detail = '']);

  final TvProblem problem;
  final String detail;

  @override
  String toString() => 'TvException(${problem.name}${detail.isEmpty ? '' : ': $detail'})';
}
