import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/help.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/store.dart';

import 'person.dart';

void main() {
  group('ir hacia atrás', () {
    test('vuelve a la pregunta anterior, y desde la primera se sale', () async {
      final house = await House.build();
      house.tv.allowsRemote = false;
      final guide = await house.openGuide();
      await Person(house, guide).follow(end: {Screen.chooseApps});
      expect(guide.canGoBack, isTrue);
      expect(guide.back(), isTrue);
      expect(guide.screen, Screen.whichHome);
      expect(guide.back(), isTrue);
      expect(guide.screen, Screen.pressHome);
      while (guide.canGoBack) {
        guide.back();
      }
      expect(guide.back(), isFalse);
    });

    test('mientras trabaja el móvil, no hace nada', () async {
      final house = await House.build();
      final guide = await house.openGuide();
      await Person(house, guide).follow(end: {Screen.opening});
      expect(guide.canGoBack, isFalse);
      expect(guide.back(), isTrue);
      expect(guide.screen, Screen.opening);
    });
  });

  test('la pantalla del móvil no se apaga mientras se está en ello', () async {
    final house = await House.build();
    final guide = await house.openGuide();
    final awake = <Screen, bool>{};
    guide.addListener(() => scheduleMicrotask(() => awake[guide.screen] = house.phone.isAwake));
    await Person(house, guide).follow();
    await Future<void>.delayed(Duration.zero);
    expect(awake[Screen.turnOff], isTrue);
    expect(awake[Screen.done], isFalse);
  });

  test('si falla algo que nadie esperaba, lo dice y se puede seguir', () async {
    final house = await House.build();
    house.phone.failure = PlatformException(code: 'phone');
    final person = Person(
      house,
      await house.openGuide(),
      instead: {
        Screen.trouble: (person) {
          house.phone.failure = null;
          person.guide.answer(0);
        },
      },
    );
    await person.follow();
    expect(person.seen.take(4), [Screen.welcome, Screen.searching, Screen.trouble, Screen.searching]);
  });

  test('si nadie hace nada en un buen rato, deja que se apague la pantalla', () async {
    final house = await House.build(tizen: '7.0');
    final person = Person(
      house,
      await house.openGuide(pace: fastPace(awake: const Duration(milliseconds: 50))),
      instead: {Screen.account: (_) {}},
    );
    await person.follow(end: {Screen.account});
    await Future<void>.delayed(Duration.zero);
    expect(house.phone.isAwake, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(house.phone.isAwake, isFalse);
  });

  test('sin app que instalar, no se queda colgado', () async {
    final house = await House.build();
    house.tv.writeAddress(phoneHost);
    await house.tv.restart();
    final guide = await house.openGuide(bundled: null);
    await Person(house, guide).follow(end: {Screen.trouble});
    expect(guide.lastProblem, isNotEmpty);
  });

  test('ni lo que se guarda ni lo que se le enseña a quien ayuda lleva el identificador de Samsung de la tele, ni el acceso', () async {
    final house = await House.build(tizen: '7.0');
    final guide = await house.openGuide();
    await Person(house, guide).follow();
    final store = await Store.open(house.folder);
    expect(store.tvs.single.version, '0.1.0');
    for (final text in [File('${house.folder.path}/tvs.json').readAsStringSync(), helpData(guide)]) {
      expect(text, isNot(contains(house.tv.deviceId)));
      expect(text, isNot(contains(samsungLogin.token)));
    }
  });
}
