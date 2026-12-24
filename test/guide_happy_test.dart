import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'person.dart';

void main() {
  group('cuando todo va bien', () {
    test('en una tele de 2022, la persona pulsa «Permitir», dice tres veces que sí y la reinicia', () async {
      final house = await House.build();
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, [
        Screen.welcome,
        Screen.searching,
        Screen.found,
        Screen.looking,
        Screen.allow,
        Screen.opening,
        Screen.seeSettings,
        Screen.typing,
        Screen.window,
        Screen.writing,
        Screen.compare,
        Screen.checking,
        Screen.halfDone,
        Screen.turnOff,
        Screen.startingUp,
        Screen.preparing,
        Screen.installing,
        Screen.done,
      ]);
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.1.0');
      expect(house.tv.launched, [TvAppSource.appId]);
      // Lo que se apunta para quien ayude dice qué ha pasado, y no lleva direcciones ni nombres.
      expect(person.guide.diary, allOf(contains('remote: accepted'), contains('install: ok')));
      expect(person.guide.diary, allOf(isNot(contains('127.0.0')), isNot(contains(house.tv.name)), isNot(contains(house.tv.deviceId))));
    });

    test('en una de 2023, además, entra en su cuenta de Samsung', () async {
      final house = await House.build(tizen: '7.0');
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.times(Screen.account), 1);
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.1.0');
    });

    test('la segunda vez no hace falta nada: está al día', () async {
      final house = await House.build();
      await Person(house, await house.openGuide()).follow();
      final person = Person(house, await house.openGuide());
      await person.follow(end: {Screen.upToDate});
      expect(person.seen, [Screen.looking, Screen.upToDate]);
    });

    test('una versión nueva se pone con un toque', () async {
      final house = await House.build(tizen: '7.0');
      await Person(house, await house.openGuide()).follow();
      final person = Person(house, await house.openGuide(bundled: '0.2.0'));
      await person.follow();
      expect(person.seen, [Screen.looking, Screen.newVersion, Screen.looking, Screen.preparing, Screen.installing, Screen.done]);
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.2.0');
    });
  });
}
