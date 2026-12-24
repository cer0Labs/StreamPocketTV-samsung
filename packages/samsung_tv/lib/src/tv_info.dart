import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'tv_problem.dart';

/// El puerto por el que una tele Samsung cuenta cómo está, con o sin modo desarrollador.
const infoPort = 8001;

/// Lo que una tele Samsung dice de sí misma en la red de casa, sin haberla preparado.
class TvInfo {
  const TvInfo({
    required this.host,
    required this.id,
    required this.name,
    required this.model,
    required this.year,
    required this.isDeveloperOn,
    required this.developerHost,
    required this.isAwake,
    this.language = '',
    this.isFrame = false,
    this.hasIconMenu = false,
  });

  /// Lee la contestación de la tele de [host]. Nulo si no es una tele Samsung.
  static TvInfo? parse(String host, String answer) {
    final Object? json;
    try {
      json = jsonDecode(answer);
    } on FormatException {
      // En ese puerto contestan también routers y otros aparatos, con una página web.
      return null;
    }
    if (json is! Map<String, Object?>) return null;
    final device = json['device'];
    if (device is! Map<String, Object?>) return null;
    String text(String key) => switch (device[key]) {
      null => '',
      final value => '$value'.trim(),
    };
    final isTizen = text('OS').toLowerCase() == 'tizen' || text('type').toLowerCase().contains('samsung');
    // Una barra de sonido de Samsung contesta como si fuera una tele.
    if (!isTizen || text('modelName').startsWith('HW-')) return null;
    return TvInfo(
      host: host,
      id: text('id'),
      name: _readable(text('name')),
      model: text('modelName'),
      year: _yearOf(text('model')),
      isDeveloperOn: text('developerMode') == '1',
      developerHost: text('developerIP'),
      isAwake: text('PowerState').toLowerCase() != 'standby',
      language: text('Language'),
      isFrame: text('FrameTVSupport') == 'true',
      hasIconMenu: _hasIconMenu(text('model')),
    );
  }

  /// Le pregunta a la tele de [host]. Nulo si no contesta o no es una tele Samsung.
  static Future<TvInfo?> read(String host, {int port = infoPort, Duration timeout = const Duration(seconds: 4)}) async {
    final answer = await _get(host, port, '/api/v2/', timeout);
    return answer == null || answer.$1 != HttpStatus.ok ? null : parse(host, answer.$2);
  }

  /// La versión que tiene la tele de [host] de la app [appId]: lo dice sin haberla preparado. Vacía si no la tiene, y nula si no
  /// contesta o no se entiende.
  static Future<String?> versionOf(String host, String appId, {int port = infoPort, Duration timeout = const Duration(seconds: 4)}) async {
    final answer = await _get(host, port, '/api/v2/applications/$appId', timeout);
    if (answer?.$1 == HttpStatus.notFound) return '';
    if (answer == null || answer.$1 != HttpStatus.ok) return null;
    try {
      return switch (jsonDecode(answer.$2)) {
        {'version': final String version} when version.isNotEmpty => version,
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  /// Lo que contesta la tele a una pregunta: el código y el texto. Nulo si no contesta.
  static Future<(int, String)?> _get(String host, int port, String path, Duration timeout) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(Uri(scheme: 'http', host: host, port: port, path: path)).timeout(timeout);
      final response = await request.close().timeout(timeout);
      return (response.statusCode, await const Utf8Decoder(allowMalformed: true).bind(response).join().timeout(timeout));
    } on Exception {
      // Una tele que se está apagando corta de cualquier manera, y no todos los fallos de la red son del mismo tipo.
      return null;
    } finally {
      client.close(force: true);
    }
  }

  final String host;

  /// Su identificador en la red: no cambia aunque cambie su dirección.
  final String id;

  /// Como la ha llamado su dueño: «Tele del salón».
  final String name;

  /// El modelo de la etiqueta: `UE43BU8000`.
  final String model;

  /// El año del modelo, si lo dice.
  final int? year;
  final bool isDeveloperOn;

  /// La dirección que se ha escrito en ella como «Host PC IP»: la única desde la que acepta apps.
  final String developerHost;

  /// Falso si está apagada con el mando: sigue en la red un rato, pero no atiende.
  final bool isAwake;

  /// El idioma en el que está, como «es_ES». Vacío si no lo dice.
  final String language;

  /// Si es una The Frame. En ellas, dejar pulsado el botón de encender casi nunca las reinicia: hay que desenchufarlas.
  final bool isFrame;

  /// Si su menú es el de Tizen 10, con una barra de dibujos arriba en vez de tres palabras.
  final bool hasIconMenu;

  /// El modelo interno empieza por el año: `22_KANTSU2E_UHD_BU8000`.
  static int? _yearOf(String model) {
    final match = RegExp(r'^(\d{2})_').firstMatch(model);
    return match == null ? null : 2000 + int.parse(match.group(1)!);
  }

  /// Las de 2026 salen con Tizen 10. Las que se han puesto al día lo dicen al final del modelo: `25_KSUE_UB_T10`.
  static bool _hasIconMenu(String model) {
    final upgrade = RegExp(r'_T(\d{2})$').firstMatch(model)?.group(1);
    return (_yearOf(model) ?? 0) >= 2026 || (upgrade != null && int.parse(upgrade) >= 10);
  }

  /// La tele antepone «[TV]» a su nombre y a veces escribe las letras como en una página web.
  static String _readable(String name) => name
      .replaceFirst(RegExp(r'^\[TV\]\s*'), '')
      .replaceAllMapped(RegExp(r'&#(\d+);'), (match) => String.fromCharCode(int.parse(match.group(1)!)))
      .replaceAll(RegExp(r'\\?&quot;'), '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .trim();
}

/// Qué le falta a la tele para poder instalar en ella.
enum Setup {
  /// Encender el modo desarrollador.
  developerOff,

  /// Tiene escrita otra dirección, no la de este móvil.
  otherAddress,

  /// Reiniciarse: lo demás está bien, pero aún no escucha.
  restart,

  /// Un momento: escucha y tiene bien la dirección, pero está atendiendo a otro y cuelga.
  busy,

  /// Nada.
  ready,
}

/// Qué le falta a [tv], si este móvil es [phone] para ella. [problem] es lo que ha pasado al llamar a su puerto de instalar, o nulo
/// si ha atendido.
Setup setupOf(TvInfo tv, {required String phone, required TvProblem? problem}) {
  // Que atienda de verdad vale más que lo que diga de sí misma.
  if (problem == null) return Setup.ready;
  if (!tv.isDeveloperOn) return Setup.developerOff;
  if (tv.developerHost != phone) return Setup.otherAddress;
  return problem == TvProblem.rejected ? Setup.busy : Setup.restart;
}

/// En qué se diferencia [written], la dirección que tiene la tele, de [right]: qué partes de las cuatro están mal. Todas, si no
/// es una dirección. La tele las compara letra por letra: «001» no es lo mismo que «1».
List<bool> wrongParts(String written, String right) {
  final (a, b) = (written.split('.'), right.split('.'));
  if (a.length != 4 || b.length != 4) return List.filled(4, true);
  return [for (var i = 0; i < 4; i++) a[i] != b[i]];
}
