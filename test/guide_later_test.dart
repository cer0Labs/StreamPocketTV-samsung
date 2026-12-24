import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samsung_tv/fake_tv.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/store.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'person.dart';

void main() {
  group('otro día', () {
    test('si el móvil tiene otro número, se cambia en la tele antes de actualizar', () async {
      final house = await House.build();
      await Person(house, await house.openGuide()).follow();
      house.tv.developerHost = '127.0.0.77';
      final person = Person(house, await house.openGuide(bundled: '0.2.0'));
      await person.follow();
      expect(
        person.seen,
        containsAllInOrder([Screen.newVersion, Screen.numberChanged, Screen.opening, Screen.compare, Screen.installing, Screen.done]),
      );
      // La tele ya conoce al móvil: no hay que volver a permitirlo.
      expect(person.seen, isNot(contains(Screen.allow)));
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.2.0');
    });

    test('si la tele ha borrado la app, la vuelve a poner', () async {
      final house = await House.build();
      await Person(house, await house.openGuide()).follow();
      house.tv.apps.clear();
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen.take(2), [Screen.looking, Screen.appGone]);
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.1.0');
    });

    test('lo que se quedó a medias se retoma donde esté la tele', () async {
      final house = await House.build();
      await Person(house, await house.openGuide()).follow(end: {Screen.halfDone});
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen.take(3), [Screen.resume, Screen.looking, Screen.turnOff]);
    });

    test('con la tele apagada, pide encenderla y sigue sola', () async {
      for (final isAsleep in [false, true]) {
        final house = await House.build();
        await Person(house, await house.openGuide()).follow();
        // Unas apagadas se van de la red, y otras siguen contestando.
        isAsleep ? house.tv.switchOff() : house.tv.isOnline = false;
        final person = Person(
          house,
          await house.openGuide(bundled: '0.2.0'),
          instead: {
            Screen.turnOnTv: (person) => house.tv
              ..isOnline = true
              ..isAwake = true,
          },
        );
        if (isAsleep) await house.tv.stopInstaller();
        await person.follow(end: isAsleep ? {Screen.turnOff} : {Screen.done});
        expect(person.seen, contains(Screen.turnOnTv));
      }
    });

    test('si la persona dice que la tele está encendida y no se la ve, se mira por qué', () async {
      final house = await House.build();
      await Person(house, await house.openGuide()).follow();
      house.phone.hasVpn = true;
      house.tv.isOnline = false;
      await Person(house, await house.openGuide(bundled: '0.2.0')).follow(end: {Screen.vpn});
    });

    test('con dos teles, avisa de la que no está al día y no se olvida de la que quedó a medias', () async {
      final house = await House.build();
      await Person(house, await house.openGuide()).follow();
      final store = await Store.open(house.folder);
      await store.rememberTv(const KnownTv(id: 'otra', host: '127.0.0.99', name: 'Cocina'));
      final guide = await house.openGuide(bundled: '0.2.0');
      await Person(house, guide).follow(end: {Screen.newVersion});
      expect((guide.knownName, guide.hasUnfinished), ('Tele del salón', true));
      guide.answer(1);
      expect(guide.screen, Screen.resume);
    });

    test('con un móvil nuevo, si la tele ya la tiene no hay que preparar nada', () async {
      final house = await House.build();
      house.tv.apps[TvAppSource.appId] = FakeApp(version: '0.1.0', author: Uint8List(3));
      final person = Person(house, await house.openGuide());
      await person.follow(end: {Screen.upToDate});
      expect(person.seen, [Screen.welcome, Screen.searching, Screen.found, Screen.looking, Screen.upToDate]);
    });
  });
}
