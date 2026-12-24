import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/copy.dart';
import 'package:streampockettv_installer/src/guide_page.dart';
import 'package:streampockettv_installer/src/help.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/theme.dart';
import 'package:streampockettv_installer/src/voice.dart';

import 'person.dart';
import 'picture.dart';
import 'still_guide.dart';

/// Enseña la pantalla en la que está [guide].
Future<void> _show(WidgetTester tester, StillGuide guide, Copy copy) async {
  final voice = Voice(guide.phone);
  await voice.prepare(copy.voice);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: appTheme(),
      home: GuidePage(guide: guide, copy: copy, voice: voice),
    ),
  );
  // Recién cambiada la pantalla, los toques no cuentan.
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  setUpAll(loadFonts);

  /// Pasa por todas las pantallas en [language], con la pantalla y la letra que se digan.
  Future<void> visit(
    WidgetTester tester,
    String language,
    Size size,
    double scale,
    Future<void> Function(String name, StillGuide guide) look,
  ) async {
    setPhone(tester, size);
    tester.platformDispatcher
      ..textScaleFactorTestValue = scale
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final (copy, guides) = (await tester.runAsync(() async => (await Copy.load(language), await StillGuide.all())))!;
    for (final (name, guide) in guides) {
      await _show(tester, guide, copy);
      final error = tester.takeException();
      expect(error, isNull, reason: '$name en $language, $size, letra $scale');
      await look(name, guide);
    }
  }

  for (final language in Copy.languages) {
    testWidgets('en $language, todo cabe en un móvil pequeño y con la letra al doble', (tester) async {
      await visit(tester, language, const Size(360, 640), 1, (_, _) async {});
      await visit(tester, language, const Size(360, 780), 2, (_, _) async {});
    });
  }

  testWidgets('los botones se aciertan, tienen nombre y se leen', (tester) async {
    final semantics = tester.ensureSemantics();
    await visit(tester, 'es', const Size(412, 915), 1, (name, _) async {
      for (final guideline in [androidTapTargetGuideline, labeledTapTargetGuideline]) {
        await expectLater(tester, meetsGuideline(guideline), reason: name);
      }
    });
    semantics.dispose();
  });

  testWidgets('los botones principales están siempre a la vista, sin bajar', (tester) async {
    await visit(tester, 'es', const Size(360, 640), 1.5, (name, guide) async {
      for (final button in find.byWidgetPredicate((widget) => widget is FilledButton || widget is OutlinedButton).evaluate()) {
        final box = button.renderObject! as RenderBox;
        final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        expect(bottom, lessThanOrEqualTo(640), reason: name);
      }
    });
  });

  testWidgets('si hay más texto debajo, una flecha lleva hasta él', (tester) async {
    setPhone(tester, const Size(360, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final (copy, guide) = (await tester.runAsync(() async => (await Copy.load('es'), await StillGuide.at(Screen.chooseSettings))))!;
    await _show(tester, guide, copy);
    await tester.pump();
    final arrow = find.byTooltip(copy.fixed('more'));
    expect(arrow, findsOneWidget);
    await tester.tap(arrow);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 12));
    expect(arrow, findsNothing);
  });

  testWidgets('en un móvil normal cabe todo, y la flecha no sale sin motivo', (tester) async {
    final copy = (await tester.runAsync(() => Copy.load('es')))!;
    await visit(tester, 'es', const Size(412, 915), 1, (name, _) async {
      expect(find.byTooltip(copy.fixed('more')), findsNothing, reason: name);
    });
  });

  testWidgets('un toque justo cuando cambia la pantalla no cuenta: no quería darle al botón que acaba de salir', (tester) async {
    setPhone(tester, const Size(412, 915));
    final (copy, guide) = (await tester.runAsync(() async => (await Copy.load('es'), await StillGuide.at(Screen.window))))!;
    await _show(tester, guide, copy);
    guide.show(Screen.compare);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Sí, es igual'));
    expect(guide.answers, isEmpty);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Sí, es igual'));
    expect(guide.answers, [0]);
  });

  testWidgets('cada botón contesta lo suyo', (tester) async {
    setPhone(tester, const Size(412, 915));
    final (copy, guide) = (await tester.runAsync(() async => (await Copy.load('es'), await StillGuide.at(Screen.window))))!;
    await _show(tester, guide, copy);
    await tester.tap(find.text('No ha salido'));
    await tester.tap(find.text('Sí, la veo'));
    expect(guide.answers, [1, 0]);
  });

  testWidgets('la ayuda explica el paso, y avisar a alguien solo dice en cuál se está', (tester) async {
    setPhone(tester, const Size(412, 915));
    final (copy, guide) = (await tester.runAsync(() async => (await Copy.load('es'), await StillGuide.at(Screen.allow))))!;
    final phone = guide.phone as FakePhone;
    await _show(tester, guide, copy);
    await tester.tap(find.text('Ayuda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Explícamelo mejor'));
    await tester.pumpAndSettle();
    expect(find.textContaining('El aviso se va solo a los treinta segundos'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ayuda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avisar a alguien'));
    await tester.pumpAndSettle();
    expect(phone.opened.single, contains('Mira la tele y elige «Permitir»'));
    expect(phone.opened.single, isNot(contains('192.168')));
  });

  testWidgets('escuchar lee la pantalla, y también las siguientes', (tester) async {
    setPhone(tester, const Size(412, 915));
    final (copy, guide) = (await tester.runAsync(() async => (await Copy.load('es'), await StillGuide.at(Screen.compare))))!;
    final phone = guide.phone as FakePhone;
    await _show(tester, guide, copy);
    await tester.tap(find.text('Escuchar'));
    await tester.pump();
    expect(find.text('Parar'), findsOneWidget);
    // El número se dice cifra a cifra.
    expect(phone.spoken.single, contains('1, 9, 2. 1, 6, 8. 1. 3, 4'));
    guide.show(Screen.halfDone);
    await tester.pump(const Duration(milliseconds: 700));
    expect(phone.spoken.last, contains('Lo más difícil ya está'));
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  test('todos los idiomas tienen los mismos textos, con los mismos huecos', () {
    Map<String, Object?> read(String language) =>
        jsonDecode(File('assets/texts/$language.json').readAsStringSync()) as Map<String, Object?>;

    /// Cada texto, con los huecos que lleva.
    Map<String, String> shape(Object? json, [String path = '']) => switch (json) {
      final Map<String, Object?> map => {for (final MapEntry(:key, :value) in map.entries) ...shape(value, '$path/$key')},
      final List<Object?> list => {for (final (index, value) in list.indexed) ...shape(value, '$path/$index')},
      final String text => {
        path: [
          if (text.isEmpty) 'vacío',
          ...(RegExp(r'\{\w+\}').allMatches(text).map((match) => match.group(0)!).toSet().toList()..sort()),
        ].join(' '),
      },
      _ => throw FormatException(path),
    };
    final spanish = shape(read('es'));
    for (final screen in Screen.values) {
      expect(spanish.keys.where((key) => RegExp('^/screens/${screen.name}[./]').hasMatch(key)), isNotEmpty, reason: screen.name);
    }
    for (final language in Copy.languages) {
      expect(shape(read(language)), spanish, reason: language);
    }
  });

  test('las palabras de la tele van en el idioma de la tele', () async {
    final copy = await Copy.load('es');
    expect(copy.tv('done'), 'Hecho');
    expect(copy.forTv('es_ES').tv('apps'), 'Aplic.');
    expect(copy.forTv('es_MX').tv('apps'), 'Apps');
    expect(copy.forTv('en_GB').tv('done'), 'Done');
    // De un idioma que no está, las del móvil.
    expect(copy.forTv('pl_PL').tv('done'), 'Hecho');
    final words = jsonDecode(File('assets/texts/tv.json').readAsStringSync()) as Map<String, Object?>;
    expect(words.keys, containsAll(Copy.languages));
    for (final MapEntry(:key, :value) in words.entries) {
      expect((value! as Map<String, Object?>).keys, (words['es_ES']! as Map<String, Object?>).keys, reason: key);
    }
  });

  test('la versión que se enseña es la de verdad', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $installerVersion+'));
  });
}
