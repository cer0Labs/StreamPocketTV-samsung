import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/screens.dart';

import 'person.dart';

void main() {
  group('preparar la tele', () {
    test('si no dejan pasar al móvil, se hace todo con el mando', () async {
      final house = await House.build();
      house.tv.allowsRemote = false;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(
        person.seen,
        containsAllInOrder([Screen.allowDenied, Screen.pressHome, Screen.whichHome, Screen.chooseApps, Screen.chooseSettings]),
      );
      expect(person.seen, containsAllInOrder([Screen.showNumbers, Screen.typeCode, Screen.window, Screen.chooseOn, Screen.boxByHand]));
      expect(house.tv.keys, isEmpty);
    });

    test('si no contestan al aviso, se vuelve a mandar', () async {
      final house = await House.build();
      house.tv.allowsRemote = null;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.allowAgain: (person) {
            house.tv.allowsRemote = true;
            person.guide.answer(0);
          },
        },
      );
      await person.follow();
      expect(person.times(Screen.allow), 2);
    });

    test('si el menú ya estaba abierto, a la segunda llega', () async {
      final house = await House.build();
      house.tv.menu.press('KEY_HOME');
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.times(Screen.opening), 2);
      expect(person.seen, isNot(contains(Screen.pressHome)));
    });

    test('en una tele sin «Directo» también llega', () async {
      final house = await House.build();
      house.tv.menu.words = 2;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.times(Screen.opening), 1);
    });

    test('si el móvil no sabe llegar, llega la persona y sigue el móvil', () async {
      final house = await House.build();
      // Más filas de las que baja.
      house.tv.menu.rows = 60;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(
        person.seen,
        containsAllInOrder([Screen.seeSettings, Screen.pressHome, Screen.chooseSettings, Screen.typing, Screen.window, Screen.writing]),
      );
    });

    test('en una de 2026 el menú lo mueve la persona', () async {
      final house = await House.build(tizen: '10.0', year: 2026);
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, isNot(contains(Screen.opening)));
      expect(person.seen, isNot(contains(Screen.whichHome)));
      expect(person.seen, containsAllInOrder([Screen.pressHome, Screen.chooseApps, Screen.chooseSettings, Screen.typing]));
    });

    test('si la tele no admite los números del móvil, se acaban escribiendo con el mando', () async {
      final house = await House.build();
      house.tv.menu.takesPhoneDigits = false;
      final person = Person(house, await house.openGuide());
      await person.follow();
      // Primero lo repite el móvil; después llega la persona hasta el sitio, y lo vuelve a escribir él; y al final, ella.
      expect(person.times(Screen.typing), 3);
      expect(person.times(Screen.otherWay), 1);
      expect(
        person.seen,
        containsAllInOrder([Screen.typeCode, Screen.window, Screen.writing, Screen.compare, Screen.boxWithPhone, Screen.boxByHand]),
      );
    });

    test('si la tele se salta el código la primera vez, el móvil lo repite sin preguntar más', () async {
      final house = await House.build();
      house.tv.menu.takesPhoneDigits = false;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.window: (person) {
            house.tv.menu.takesPhoneDigits = true;
            person.act();
          },
        },
      );
      await person.follow();
      expect(person.times(Screen.typing), 2);
      expect(person.seen, isNot(contains(Screen.otherWay)));
    });

    test('si se cierra la ventana sin querer, se vuelve a abrir', () async {
      final house = await House.build();
      var isFirst = true;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.compare: (person) {
            // Pulsa «Cancelar» con el mando y dice que está igual.
            if (isFirst) person.press('RIGHT ENTER');
            isFirst ? person.guide.answer(0) : person.act();
            isFirst = false;
          },
        },
      );
      await person.follow();
      expect(
        person.seen,
        containsAllInOrder([
          Screen.checking,
          Screen.secondNotice,
          Screen.pressAccept,
          Screen.typing,
          Screen.window,
          Screen.chooseOn,
          Screen.boxWithPhone,
        ]),
      );
    });

    test('si alguien lo termina por su cuenta, la guía se adelanta', () async {
      final house = await House.build();
      final person = Person(house, await house.openGuide(), instead: {Screen.compare: (person) => house.tv.writeAddress(phoneHost)});
      await person.follow();
      expect(person.seen, containsAllInOrder([Screen.compare, Screen.checking, Screen.halfDone]));
    });

    test('una tele de otro año con el menú de 2026 se trata como las de 2026', () async {
      final house = await House.build(tizen: '10.0', year: 2025);
      house.tv.upgrade = '_T10';
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, isNot(contains(Screen.opening)));
    });

    test('con una VPN no se da un número que no serviría', () async {
      final house = await House.build();
      house.phone
        ..address = '10.8.0.2'
        ..hasVpn = true;
      final person = Person(house, await house.openGuide());
      await person.follow(end: {Screen.vpn});
      expect(person.seen, isNot(contains(Screen.allow)));
    });

    test('si al rellenarla sola sale mal, se hace casilla a casilla', () async {
      final house = await House.build();
      house.tv.menu.jumps = true;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(
        person.seen,
        containsAllInOrder([Screen.compare, Screen.chooseOn, Screen.boxWithPhone, Screen.compare, Screen.pressAccept, Screen.halfDone]),
      );
    });

    test('si dicen que está igual y no lo está, se ve y se repite', () async {
      final house = await House.build();
      house.tv.menu.jumps = true;
      var isFirst = true;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.compare: (person) {
            isFirst ? person.guide.answer(0) : person.act();
            isFirst = false;
          },
        },
      );
      await person.follow();
      expect(person.seen, contains(Screen.wrongNumber));
    });

    test('si la tele no cuenta nada hasta reiniciarse, no se le echa la culpa a nadie', () async {
      final house = await House.build();
      house.tv.tellsLate = true;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, containsAllInOrder([Screen.checking, Screen.secondNotice, Screen.halfDone, Screen.turnOff, Screen.done]));
      expect(person.seen, isNot(contains(Screen.wrongNumber)));
    });
  });
}
