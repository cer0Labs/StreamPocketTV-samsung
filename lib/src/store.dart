import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:samsung_tv/samsung_tv.dart';

/// Lo que se recuerda de una tele. No sale del móvil.
class KnownTv {
  const KnownTv({
    required this.id,
    required this.host,
    required this.name,
    this.pass = '',
    this.version = '',
    this.package = '',
    this.usesAccount = false,
  });

  /// El identificador que da la tele en la red: no cambia aunque cambie su dirección.
  final String id;
  final String host;
  final String name;

  /// El pase para usar el móvil como mando sin que la tele vuelva a preguntar.
  final String pass;

  /// La versión de la app que se le puso. Vacía si aún no se ha terminado.
  final String version;

  /// El identificador de paquete con el que se le puso, si no es el de siempre: hay teles que lo tienen reservado para otro.
  final String package;

  /// Si se le puso con la firma de una cuenta de Samsung y no con la que trae la app. Hay que seguir con la misma: si cambia quien
  /// firma, la tele obliga a quitar la app, con sus datos.
  final bool usesAccount;

  KnownTv copyWith({String? host, String? name, String? pass, String? version, String? package, bool? usesAccount}) => KnownTv(
    id: id,
    host: host ?? this.host,
    name: name ?? this.name,
    pass: pass ?? this.pass,
    version: version ?? this.version,
    package: package ?? this.package,
    usesAccount: usesAccount ?? this.usesAccount,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'host': host,
    'name': name,
    'pass': pass,
    'version': version,
    'package': package,
    'usesAccount': usesAccount,
  };

  static KnownTv? fromJson(Object? json) {
    if (json case {'id': final String id, 'host': final String host}) {
      String text(String key) => json[key] is String ? json[key]! as String : '';
      return KnownTv(
        id: id,
        host: host,
        name: text('name'),
        pass: text('pass'),
        version: text('version'),
        package: text('package'),
        usesAccount: json['usesAccount'] == true,
      );
    }
    return null;
  }
}

/// Lo que se guarda en la carpeta privada de la app.
class Store {
  Store._(this._folder, this._tvs);

  /// Lee lo guardado en [folder]. Lo que no se entienda se da por no guardado.
  static Future<Store> open(Directory folder) async {
    final json = await _read(File('${folder.path}/$_tvsFile'));
    return Store._(folder, [if (json case {'tvs': final List<Object?> tvs}) ...tvs.map(KnownTv.fromJson).nonNulls]);
  }

  static const _walletFile = 'wallet.json';
  static const _tvsFile = 'tvs.json';

  final Directory _folder;

  /// La última usada va la primera.
  final List<KnownTv> _tvs;

  List<KnownTv> get tvs => List.unmodifiable(_tvs);

  /// Lo que se sabe de la tele [id], o nulo si es nueva.
  KnownTv? tv(String id) => _tvs.where((tv) => tv.id == id).firstOrNull;

  /// Guarda lo que se sabe de [tv].
  Future<void> rememberTv(KnownTv tv) async {
    _tvs
      ..removeWhere((known) => known.id == tv.id)
      ..insert(0, tv);
    try {
      await _write(File('${_folder.path}/$_tvsFile'), {'tvs': _tvs});
    } on FileSystemException {
      // En el móvil no cabe nada más. Hoy no hace falta: solo se notará otro día.
    }
  }

  /// La clave y los certificados. La primera vez hace la clave, que tarda unos segundos.
  Future<Wallet> wallet() async {
    final file = File('${_folder.path}/$_walletFile');
    if (file.existsSync()) {
      try {
        return Wallet.fromJson((await _read(file))!);
      } catch (_) {
        // Está estropeada. Se aparta en vez de borrarla: con ella se firmó lo que haya en las teles.
        await file.rename('${file.path}.bad');
      }
    }
    final wallet = Wallet(key: RsaKey.fromDer(await compute(_newKey, null)));
    await saveWallet(wallet);
    return wallet;
  }

  Future<void> saveWallet(Wallet wallet) => _write(File('${_folder.path}/$_walletFile'), wallet.toJson());

  static Uint8List _newKey(void _) => RsaKey.generate().toDer();

  static Future<Map<String, Object?>?> _read(File file) async {
    try {
      final json = jsonDecode(await file.readAsString());
      return json is Map<String, Object?> ? json : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Escribe aparte y cambia uno por otro: si el móvil se apaga a medias, queda el de antes.
  static Future<void> _write(File file, Object? json) async {
    final next = File('${file.path}.new');
    await next.writeAsString(jsonEncode(json), flush: true);
    await next.rename(file.path);
  }
}
