import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/screens.dart';

import 'person.dart';

void main() {
  group('apagar y encender', () {
    test('si solo se duerme, se vuelve a pedir', () async {
      final house = await House.build();
      var isFirst = true;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.turnOff: (person) {
            isFirst ? house.tv.switchOff() : person.act();
            isFirst = false;
          },
          Screen.onlyAsleep: (person) {
            house.tv.switchOn();
            person.guide.answer(0);
          },
        },
      );
      await person.follow();
      expect(person.times(Screen.turnOff), 2);
    });

    test('si con el botón solo se duerme, a la segunda se desenchufa', () async {
      final house = await House.build();
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.turnOff: (_) => house.tv.switchOff(),
          Screen.onlyAsleep: (person) {
            house.tv.switchOn();
            person.guide.answer(0);
          },
        },
      );
      await person.follow();
      expect(person.times(Screen.turnOff), 2);
      expect(person.seen, containsAllInOrder([Screen.onlyAsleep, Screen.unplug, Screen.preparing]));
    });

    test('si vuelve y sigue sin dejar instalar, se desenchufa', () async {
      final house = await House.build();
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          // Se va de la red y vuelve, pero sin reiniciarse.
          Screen.turnOff: (person) {
            house.tv.isOnline = false;
            Timer(const Duration(milliseconds: 600), () => house.tv.isOnline = true);
          },
        },
      );
      await person.follow();
      expect(person.seen, containsAllInOrder([Screen.startingUp, Screen.unplug, Screen.preparing, Screen.done]));
    });

    test('una The Frame se desenchufa, sin probar antes con el botón', () async {
      final house = await House.build();
      house.tv.isFrame = true;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, containsAllInOrder([Screen.halfDone, Screen.unplug, Screen.preparing]));
      expect(person.seen, isNot(contains(Screen.turnOff)));
    });

    test('si se apaga también el wifi, espera a que vuelva', () async {
      final house = await House.build();
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.turnOff: (person) {
            house.phone.hasWifi = false;
            unawaited(house.tv.restart(time: const Duration(milliseconds: 2500)));
          },
          Screen.lostWifi: (person) => house.phone.hasWifi = true,
        },
      );
      await person.follow();
      expect(person.seen, contains(Screen.lostWifi));
    });
  });
}
