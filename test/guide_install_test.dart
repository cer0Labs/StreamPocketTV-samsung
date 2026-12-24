import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'person.dart';

void main() {
  group('instalar', () {
    /// Una casa con la tele ya preparada.
    Future<House> ready({String tizen = '6.5'}) async {
      final house = await House.build(tizen: tizen);
      house.tv.writeAddress(phoneHost);
      await house.tv.restart();
      return house;
    }

    test('con la tele ya preparada, va directo', () async {
      final house = await ready();
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, [
        Screen.welcome,
        Screen.searching,
        Screen.found,
        Screen.looking,
        Screen.preparing,
        Screen.installing,
        Screen.done,
      ]);
    });

    test('una copia de otro móvil se cambia, si la persona quiere', () async {
      final house = await ready();
      house.tv.apps[TvAppSource.appId] = FakeApp(version: '0.0.1', author: Uint8List(3));
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.times(Screen.oldCopy), 1);
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.1.0');
    });

    test('si la tele tiene reservado el identificador, entra con otro sin molestar, y las actualizaciones también', () async {
      final house = await ready();
      house.tv.blocked.add('StrmPocket');
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(house.tv.apps.keys, ['StrmPockTV.StreamPocketTV']);
      expect(person.seen, isNot(contains(Screen.trouble)));

      await Person(house, await house.openGuide()).follow(end: {Screen.upToDate});
      await Person(house, await house.openGuide(bundled: '0.2.0')).follow();
      expect(house.tv.apps['StrmPockTV.StreamPocketTV']?.version, '0.2.0');
    });

    test('un permiso de Samsung que aún no vale se espera, sin volver a entrar', () async {
      final house = await ready(tizen: '8.0');
      house.tv.clock = () => DateTime.now().subtract(const Duration(minutes: 6));
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.waiting: (_) {
            house.tv.clock = DateTime.now;
          },
        },
      );
      await person.follow();
      expect(person.times(Screen.waiting), 1);
      expect(person.times(Screen.account), 1);
    });

    test('si el certificado de Samsung no le vale a la tele, se pide otra vez', () async {
      final house = await ready(tizen: '8.0');
      final good = house.tv.samsungIssuers;
      house.tv.samsungIssuers = [];
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.account: (person) {
            if (person.times(Screen.account) == 2) house.tv.samsungIssuers = good;
            person.act();
          },
        },
      );
      await person.follow();
      expect(person.times(Screen.account), 2);
      expect(person.seen, isNot(contains(Screen.trouble)));
    });

    test('si la tele no tiene internet, lo intenta otra vez antes de decir nada', () async {
      final house = await ready(tizen: '8.0');
      house.tv.hasInternet = false;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.tvOffline: (person) {
            house.tv.hasInternet = true;
            person.guide.answer(0);
          },
        },
      );
      await person.follow();
      expect(person.times(Screen.installing), 3);
      expect(person.times(Screen.tvOffline), 1);
    });

    test('si hay que reiniciarla para que instale, se espera a que la desenchufen, sin insistir', () async {
      final house = await ready();
      house.tv.needsRestart = true;
      final person = Person(
        house,
        await house.openGuide(),
        // Tarda un rato en llegar al enchufe.
        instead: {Screen.unplug: (person) => Timer(const Duration(milliseconds: 300), person.act)},
      );
      await person.follow();
      expect(person.times(Screen.installing), 2);
      expect(person.times(Screen.unplug), 1);
    });

    test('una más nueva que puso otro móvil se deja como está', () async {
      final house = await ready(tizen: '8.0');
      house.tv.apps[TvAppSource.appId] = FakeApp(version: '0.3.0', author: Uint8List(3));
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.3.0');
      expect(person.seen, isNot(contains(Screen.account)));
    });

    test('la cuenta atrás del permiso solo se ve una vez', () async {
      final house = await ready(tizen: '8.0');
      house.samsung.startsIn = const Duration(milliseconds: 900);
      final person = Person(house, await house.openGuide(pace: fastPace(permission: const Duration(seconds: 2))));
      await person.follow();
      expect(person.times(Screen.waiting), 1);
    });

    test('si Samsung falla después de entrar, no se vuelve a pedir la cuenta', () async {
      final house = await ready(tizen: '8.0');
      house.samsung.status = HttpStatus.badGateway;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.samsungDown: (person) {
            house.samsung.status = HttpStatus.ok;
            person.guide.answer(0);
          },
        },
      );
      await person.follow();
      expect(person.times(Screen.account), 1);
    });

    test('sin sitio, explica cómo se borra una app', () async {
      final house = await ready();
      house.tv.hasSpace = false;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.howToDelete: (person) {
            house.tv.hasSpace = true;
            person.guide.answer(0);
          },
        },
      );
      await person.follow();
      expect(person.seen, containsAllInOrder([Screen.noSpace, Screen.howToDelete, Screen.done]));
    });

    test('si la tele se va a medias, la espera y acaba', () async {
      final house = await ready();
      house.tv.stepTime = const Duration(milliseconds: 60);
      var isFirst = true;
      final person = Person(
        house,
        await house.openGuide(),
        instead: {
          Screen.installing: (_) {
            if (!isFirst) return;
            isFirst = false;
            Timer(const Duration(milliseconds: 90), () => unawaited(house.tv.restart(time: const Duration(milliseconds: 100))));
          },
          Screen.lostTv: (_) {},
        },
      );
      await person.follow();
      expect(person.seen, contains(Screen.lostTv));
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.1.0');
    });

    test('dice de quién es la culpa si Samsung no da el certificado', () async {
      for (final (status, screen) in [
        (HttpStatus.forbidden, Screen.tooManyTries),
        (HttpStatus.unauthorized, Screen.accountRefused),
        (HttpStatus.badGateway, Screen.samsungDown),
      ]) {
        final house = await ready(tizen: '9.0');
        house.samsung.status = status;
        await Person(house, await house.openGuide()).follow(end: {screen});
      }
    });

    test('si una tele de 2022 no admite la firma que trae, se usa la de una cuenta', () async {
      final house = await ready();
      house.tv.trustsHome = false;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, containsAllInOrder([Screen.installing, Screen.account, Screen.installing, Screen.done]));

      // Y se sigue usando la misma: con la otra, la tele obligaría a quitar la app para actualizarla.
      house.tv.trustsHome = true;
      final again = Person(house, await house.openGuide(bundled: '0.2.0'));
      await again.follow();
      expect(again.seen, isNot(contains(Screen.oldCopy)));
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.2.0');
    });

    test('sin firmar, todas las teles piden la cuenta', () async {
      final house = await ready();
      final person = Person(house, await house.openGuide(isSigned: false));
      await person.follow();
      expect(person.times(Screen.account), 1);
    });

    test('una cuenta sin correo también vale; si Samsung no la quiere, se explica. Y cancelar no rompe nada', () async {
      final house = await ready(tizen: '9.0');
      final guide = await house.openGuide();
      final person = Person(house, guide, instead: {Screen.account: (_) {}});
      await person.follow(end: {Screen.account});
      await guide.signedIn(const SignInCancelled());
      expect(guide.screen, Screen.account);
      const noEmail = SignedIn(SamsungLogin(token: 'x', userId: 'x', email: ''));
      house.samsung.wantsEmail = true;
      await guide.signedIn(noEmail);
      expect(guide.screen, Screen.noEmail);
      house.samsung.wantsEmail = false;
      await guide.signedIn(noEmail);
      expect(guide.screen, Screen.done);
    });
  });
}
