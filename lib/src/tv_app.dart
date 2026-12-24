import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:samsung_tv/samsung_tv.dart';

/// De dónde sale la app que se pone en la tele: la que trae el instalador o, si hay una más nueva publicada, esa. Una descarga solo vale
/// si la firmó la misma clave que la que trae: aunque alguien se hiciera con la cuenta de GitHub, no podría poner otra cosa en las teles.
class TvAppSource {
  TvAppSource({required this.folder, Uri? releases, AssetBundle? bundle})
    : _releases = releases ?? Uri.parse('https://api.github.com/repos/cer0Labs/StreamPocketTV-samsung/releases/latest'),
      _bundle = bundle ?? rootBundle;

  /// El identificador de StreamPocketTV en la tele. No se instala ninguna otra cosa.
  static const appId = 'StrmPocket.StreamPocketTV';

  final Directory folder;
  final Uri _releases;
  final AssetBundle _bundle;

  File get _downloaded => File('${folder.path}/StreamPocketTV.wgt');

  /// La más nueva que se pueda conseguir. Nula si el instalador no trae ninguna y tampoco se puede descargar.
  Future<TvPackage?> latest() async {
    final bundled = await _bundled();
    final author = bundled == null ? null : authorOf(bundled.bytes);
    if (author == null) return bundled;

    /// [bytes], si es la app, es más nueva que [other] y es de quien tiene que ser.
    TvPackage? newer(Uint8List bytes, TvPackage other) {
      final package = _read(bytes);
      if (package == null || compareVersions(package.version, other.version) <= 0) return null;
      final itsAuthor = authorOf(bytes);
      return itsAuthor != null && sha256Of(itsAuthor) == sha256Of(author) ? package : null;
    }

    var best = bundled!;
    try {
      if (_downloaded.existsSync()) best = newer(await _downloaded.readAsBytes(), best) ?? best;
      if (await _published() case (:final version, :final address, :final size) when compareVersions(version, best.version) > 0) {
        if (newer(await _download(address, size), best) case final package?) {
          best = package;
          await _downloaded.writeAsBytes(package.bytes, flush: true);
        }
      }
    } on Exception {
      // Sin internet, sin nada publicado o sin sitio en el móvil: se instala la que haya.
    }
    return best;
  }

  Future<TvPackage?> _bundled() async {
    try {
      final data = await _bundle.load('assets/tv/StreamPocketTV.wgt');
      return _read(Uint8List.sublistView(data));
    } on FlutterError {
      return null;
    }
  }

  static TvPackage? _read(Uint8List bytes) {
    try {
      final package = TvPackage.read(bytes);
      return package.appId == appId ? package : null;
    } catch (_) {
      // Un fichero a medias puede fallar de cualquier manera, y no tiene que impedir abrir el instalador.
      return null;
    }
  }

  /// La última publicada en GitHub: un fichero llamado `StreamPocketTV-1.2.3.wgt`.
  Future<({String version, Uri address, int size})?> _published() async {
    final json = jsonDecode(utf8.decode(await _download(_releases, 1 << 20, patience: const Duration(seconds: 6))));
    if (json case {'assets': final List<Object?> assets}) {
      for (final asset in assets) {
        if (asset case {'name': final String name, 'browser_download_url': final String address, 'size': final int size}) {
          final version = RegExp(r'^StreamPocketTV-(\d+(?:\.\d+)+)\.wgt$').firstMatch(name)?.group(1);
          if (version != null) return (version: version, address: Uri.parse(address), size: size);
        }
      }
    }
    return null;
  }

  static Future<Uint8List> _download(Uri address, int most, {Duration patience = const Duration(seconds: 60)}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      return await () async {
        final request = await client.getUrl(address);
        // GitHub rechaza las peticiones que no dicen quiénes son.
        request.headers.set(HttpHeaders.userAgentHeader, 'StreamPocketTV-samsung');
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) throw HttpException('${response.statusCode}');
        final bytes = BytesBuilder(copy: false);
        await for (final piece in response) {
          bytes.add(piece);
          if (bytes.length > most) throw const HttpException('más grande de lo que decía');
        }
        return bytes.takeBytes();
      }().timeout(patience);
    } finally {
      client.close(force: true);
    }
  }
}
