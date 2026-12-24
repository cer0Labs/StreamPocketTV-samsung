import 'dart:convert';
import 'dart:typed_data';

import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:test/test.dart';

String _answer(Map<String, Object?> device) => jsonEncode({'device': device, 'type': 'Samsung SmartTV', 'version': '2.0.25'});

void main() {
  group('lo que dice la tele', () {
    test('se entiende', () {
      final tv = TvInfo.parse(
        '192.168.1.40',
        _answer({
          'OS': 'Tizen',
          'PowerState': 'on',
          'developerIP': '192.168.1.34',
          'developerMode': '1',
          'id': 'uuid:0000',
          'model': '22_KANTSU2E_UHD_BU8000',
          'modelName': 'UE43BU8000KXXC',
          'name': '[TV] Tele del salón',
          'type': 'Samsung SmartTV',
        }),
      )!;
      expect((tv.name, tv.model, tv.year), ('Tele del salón', 'UE43BU8000KXXC', 2022));
      expect((tv.isDeveloperOn, tv.developerHost, tv.isAwake), (true, '192.168.1.34', true));
    });

    test('se entiende con lo mínimo, y con un nombre escrito como en una web', () {
      final tv = TvInfo.parse(
        '192.168.1.40',
        _answer({'type': 'Samsung SmartTV', 'name': '[TV] Sal&#243;n &amp; cocina', 'PowerState': 'standby'}),
      )!;
      expect((tv.name, tv.year, tv.isDeveloperOn, tv.developerHost, tv.isAwake), ('Salón & cocina', null, false, '', false));
    });

    test('se lee un nombre con comillas mal escritas', () {
      expect(TvInfo.parse('192.168.1.40', _answer({'type': 'Samsung SmartTV', 'name': r'43\&quot; QLED'}))!.name, '43" QLED');
    });

    test('dice su idioma, si es una The Frame y qué menú tiene', () {
      TvInfo tv(Map<String, Object?> more) => TvInfo.parse('192.168.1.40', _answer({'type': 'Samsung SmartTV', ...more}))!;
      expect((tv({}).language, tv({}).isFrame), ('', false));
      expect(tv({'Language': 'es_ES'}).language, 'es_ES');
      expect(tv({'FrameTVSupport': 'true'}).isFrame, isTrue);
      expect(tv({'FrameTVSupport': 'false'}).isFrame, isFalse);
      // Modelos vistos en teles de verdad.
      for (final model in ['26_RSM_QD_ATA', '25_KSUE_UB_T10']) {
        expect(tv({'model': model}).hasIconMenu, isTrue, reason: model);
      }
      for (final model in ['22_KANTSU2E_UB2', '23_X22U_UHD_T09', '23_PONTUSML_UHD_OS80', '']) {
        expect(tv({'model': model}).hasIconMenu, isFalse, reason: model);
      }
    });

    test('un router u otro aparato no es una tele Samsung', () {
      final soundbar = _answer({'type': 'Samsung SmartTV', 'OS': 'Tizen', 'modelName': 'HW-Q800'});
      for (final answer in [
        '<html></html>',
        '',
        '[]',
        '{}',
        '{"device":"x"}',
        _answer({'type': 'Roku', 'OS': 'Roku'}),
        soundbar,
      ]) {
        expect(TvInfo.parse('192.168.1.1', answer), isNull, reason: answer);
      }
    });

    test('se le pregunta por la red, y apagada no contesta', () async {
      final tv = await FakeTv.start();
      addTearDown(tv.stop);
      expect((await TvInfo.read('127.0.0.1', port: tv.infoPort))?.name, 'Tele del salón');
      expect(await TvInfo.versionOf('127.0.0.1', 'Una.App', port: tv.infoPort), isEmpty);
      tv.apps['Una.App'] = FakeApp(version: '1.0', author: Uint8List(0));
      expect(await TvInfo.versionOf('127.0.0.1', 'Una.App', port: tv.infoPort), '1.0');
      tv.isOnline = false;
      expect(await TvInfo.read('127.0.0.1', port: tv.infoPort), isNull);
      expect(await TvInfo.versionOf('127.0.0.1', 'Una.App', port: tv.infoPort), isNull);
    });
  });

  test('sabe qué falta por preparar', () {
    TvInfo tv({bool isDeveloperOn = true, String developerHost = '192.168.1.34'}) => TvInfo(
      host: '192.168.1.40',
      id: '',
      name: '',
      model: '',
      year: 2022,
      isDeveloperOn: isDeveloperOn,
      developerHost: developerHost,
      isAwake: true,
    );
    Setup setup(TvInfo tv, TvProblem? problem) => setupOf(tv, phone: '192.168.1.34', problem: problem);

    expect(setup(tv(isDeveloperOn: false, developerHost: '0.0.0.0'), TvProblem.notListening), Setup.developerOff);
    expect(setup(tv(developerHost: '192.168.1.84'), TvProblem.notListening), Setup.otherAddress);
    // Escucha, pero cuelga: solo atiende al otro.
    expect(setup(tv(developerHost: '192.168.1.84'), TvProblem.rejected), Setup.otherAddress);
    expect(setup(tv(developerHost: '192.168.001.034'), TvProblem.rejected), Setup.otherAddress);
    expect(setup(tv(), TvProblem.notListening), Setup.restart);
    expect(setup(tv(), TvProblem.unreachable), Setup.restart);
    expect(setup(tv(), TvProblem.rejected), Setup.busy);
    // Hay teles que dicen que no está encendido, y atienden.
    expect(setup(tv(isDeveloperOn: false), null), Setup.ready);
  });

  test('dice en qué parte del número está el error', () {
    expect(wrongParts('192.168.1.34', '192.168.1.34'), [false, false, false, false]);
    expect(wrongParts('192.168.1.84', '192.168.1.34'), [false, false, false, true]);
    expect(wrongParts('192.186.1.34', '192.168.1.34'), [false, true, false, false]);
    // La tele las compara letra por letra: con ceros delante no vale.
    expect(wrongParts('192.168.001.034', '192.168.1.34'), [false, false, true, true]);
    expect(wrongParts('', '192.168.1.34'), [true, true, true, true]);
  });
}
