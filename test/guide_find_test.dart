import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/screens.dart';

import 'person.dart';

void main() {
  group('encontrar la tele', () {
    test('sin wifi lo dice, y al volver con ella sigue', () async {
      final house = await House.build();
      house.phone.hasWifi = false;
      final guide = await house.openGuide();
      final person = Person(
        house,
        guide,
        instead: {
          Screen.noWifi: (_) {
            guide.answer(0);
            // La wifi tarda un poco en conectarse, y ya nadie toca nada.
            Timer(const Duration(milliseconds: 60), () => house.phone.hasWifi = true);
          },
        },
      );
      await person.follow(end: {Screen.found});
      expect(house.phone.opened, ['wifi']);
      expect(person.seen, [Screen.welcome, Screen.searching, Screen.noWifi, Screen.searching, Screen.found]);
    });

    test('si está apagada pregunta, y la encuentra en cuanto se enciende', () async {
      final house = await House.build();
      house.tv.isOnline = false;
      final person = Person(house, await house.openGuide(), instead: {Screen.notFoundOn: (person) => house.tv.isOnline = true});
      await person.follow(end: {Screen.found});
      expect(person.seen, contains(Screen.notFoundOn));
    });

    test('si no aparece y hay una VPN, pide apagarla', () async {
      final house = await House.build();
      house.tv.isOnline = false;
      house.phone.hasVpn = true;
      await Person(house, await house.openGuide()).follow(end: {Screen.vpn});
    });

    test('si el móvil no deja a la app ver la red de casa, lo dice', () async {
      final house = await House.build();
      house.tv.isOnline = false;
      house.phone.isAllowed = false;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.networkDenied: (person) {
            person.guide.answer(0);
            house.phone.isAllowed = true;
            house.tv.isOnline = true;
          },
        },
      );
      await person.follow(end: {Screen.found});
      expect(house.phone.opened, ['settings']);
    });

    test('un iPhone avisa antes de lo que va a preguntar, y al acabar dice que ya se puede salir', () async {
      final house = await House.build();
      house.phone.isIPhone = true;
      final guide = await house.openGuide();
      final person = Person(house, guide);
      await person.follow(end: {Screen.found});
      expect(person.seen, [Screen.welcome, Screen.askNetwork, Screen.searching, Screen.found]);
      guide.leave();
      expect(guide.screen, Screen.leave);
      guide.resumed();
      expect(guide.screen, Screen.welcome);
    });

    test('si dicen que no es la suya sin querer, volver atrás no enseña una lista vacía', () async {
      final house = await House.build();
      final guide = await house.openGuide();
      await Person(house, guide, instead: {Screen.found: (person) => person.guide.answer(1)}).follow(end: {Screen.notFoundOn});
      while (guide.canGoBack) {
        guide.back();
        expect(guide.screen, isNot(Screen.found));
      }
    });

    test('una anterior a 2022 no vale, y se dice antes de hacer nada', () async {
      final house = await House.build(tizen: '6.0', year: 2021);
      final person = Person(house, await house.openGuide());
      await person.follow(end: {Screen.tooOld});
      expect(person.seen, [Screen.welcome, Screen.searching, Screen.found, Screen.tooOld]);
    });
  });
}
