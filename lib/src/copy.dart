import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';

import 'screens.dart';

/// Lo que dice una pantalla.
class ScreenCopy {
  const ScreenCopy({required this.title, required this.body, required this.buttons, required this.aloud, required this.more});

  final String title;
  final String body;

  /// El principal y el otro. Vacío el que no haya.
  final List<String> buttons;

  /// Lo que se lee en voz alta: se entiende sin ver los dibujos.
  final String aloud;

  /// La explicación más larga, para quien pide ayuda. Vacía si no hay más que decir.
  final String more;
}

/// Los textos de un idioma, de `assets/texts`, y las palabras que salen en la tele, que puede estar en otro.
class Copy {
  Copy._(this.language, this._json, this._tvWords, [this._tvLanguage = '']);

  /// Los idiomas que hay. El primero es el de quien usa otro.
  static const languages = ['en', 'es', 'fr', 'de', 'it', 'pt', 'ru', 'zh'];

  /// El que le toca a un móvil en [locale]. Quien lo tiene en catalán, en euskera o en gallego entiende mejor el español que el inglés.
  static String languageFor(Locale locale) => switch (locale.languageCode) {
    final language when languages.contains(language) => language,
    'ca' || 'eu' || 'gl' => 'es',
    _ => languages.first,
  };

  static Future<Copy> load(String language) async {
    Future<Map<String, Object?>> read(String name) async =>
        jsonDecode(await rootBundle.loadString('assets/texts/$name.json')) as Map<String, Object?>;
    return Copy._(language, await read(language), await read('tv'));
  }

  /// Los mismos textos para una tele que está en [tvLanguage], como «es_ES».
  Copy forTv(String tvLanguage) => tvLanguage == _tvLanguage ? this : Copy._(language, _json, _tvWords, tvLanguage);

  final String language;
  final Map<String, Object?> _json;
  final Map<String, Object?> _tvWords;
  final String _tvLanguage;

  /// La voz, como «es-ES», y el idioma de la página de Samsung, como «es_ES».
  String get voice => _json['voice']! as String;
  String get samsung => _json['samsung']! as String;

  Map<String, Object?> _group(String name) => _json[name]! as Map<String, Object?>;

  /// Un texto que sale en varias pantallas. [values] rellena sus huecos: `{time}`.
  String fixed(String name, [Map<String, String> values = const {}]) => _fill(_group('fixed')[name]! as String, values);

  /// Una palabra tal como sale en la tele. Si no se sabe en qué idioma está, en el del móvil.
  String tv(String name) {
    final words = _tvWords[_tvLanguage] ?? _tvWords[_tvLanguage.split('_').first] ?? _tvWords[samsung] ?? _tvWords[language];
    return (words! as Map<String, Object?>)[name]! as String;
  }

  /// Lo que dice [screen]. Las hay con varias versiones: [variant] elige.
  ScreenCopy of(Screen screen, {String variant = '', Map<String, String> values = const {}}) {
    final json = _group('screens')[variant.isEmpty ? screen.name : '${screen.name}.$variant']! as Map<String, Object?>;
    String text(String name) => _fill(json[name] as String? ?? '', values);
    return ScreenCopy(
      title: _unbroken(text('title')),
      body: _unbroken(text('body')),
      buttons: [for (final button in json['buttons'] as List<Object?>? ?? const []) _unbroken(_fill(button! as String, values))],
      aloud: text('aloud'),
      more: text('more'),
    );
  }

  /// Que no se parta al final de una línea lo que hay que leer junto: «Wi-Fi», «1 2 3 4 5», «62 %».
  static String _unbroken(String text) =>
      text.replaceAll('Wi-Fi', 'Wi\u2011Fi').replaceAllMapped(RegExp(r'(?<=\d) (?=[\d%])'), (_) => '\u00a0');

  static String _fill(String text, Map<String, String> values) =>
      text.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) => values[match.group(1)] ?? match.group(0)!);
}
