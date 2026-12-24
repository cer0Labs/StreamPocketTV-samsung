import 'dart:async';
import 'dart:typed_data';

import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:samsung_tv/src/sdb.dart';
import 'package:samsung_tv/src/zip.dart';
import 'package:test/test.dart';

import 'support.dart';

/// Firma la muestra con [profile] y la instala en [tv].
Future<InstallReport> _install(FakeTv tv, SigningProfile profile, {void Function(double)? onProgress}) async {
  final installer = installerFor(tv);
  final details = await installer.readDetails();
  return installer.install(sample, signPackage(sampleBytes, profile), details, onProgress: onProgress);
}

void main() {
  group('una tele de 2022', () {
    test('admite la app firmada en casa, sin cuenta de Samsung, la abre y no guarda restos', () async {
      final tv = await readyTv();
      final installer = installerFor(tv);
      final details = await installer.readDetails();
      expect((details.id, details.tizen, details.folder), (tv.deviceId, '6.5', '/home/owner/share/tmp/sdk_tools'));
      expect(await installer.installedVersion(sample.appId), isNull);

      final progress = <double>[];
      final signed = signPackage(sampleBytes, sdk.profile(testKey));
      final report = await installer.install(sample, signed, details, onProgress: progress.add);

      expect(report.failure, isNull, reason: report.log);
      expect(progress, orderedEquals([...progress]..sort()));
      expect(progress.last, 1);
      expect(await installer.installedVersion(sample.appId), '1.2.3');
      expect(tv.files, isEmpty);
      await installer.launch(sample.appId);
      expect(tv.launched, [sample.appId]);
    });

    test('la actualiza si la clave es la misma, aunque el certificado sea otro', () async {
      final tv = await readyTv();
      expect((await _install(tv, sdk.profile(testKey))).failure, isNull);
      expect((await _install(tv, sdk.profile(testKey, from: DateTime.utc(2025)))).failure, isNull);
    });

    test('la sigue admitiendo cuando caduque quien emite esos certificados, el 1 de enero de 2027, y con el reloj sin poner', () async {
      final tv = await readyTv();
      final profile = sdk.profile(testKey);
      for (final date in [DateTime.utc(1970), DateTime.utc(2026, 12, 24), DateTime.utc(2027, 1, 2), DateTime.utc(2040)]) {
        tv.clock = () => date;
        expect((await _install(tv, profile)).failure, isNull, reason: '$date');
      }
    });

    test('con un certificado de un año entero dejaría de admitirla ese día: por eso se hace más corto', () async {
      final tv = await readyTv();
      final profile = sdk.profile(testKey, from: DateTime.utc(2026, 12), until: DateTime.utc(2027, 12));
      tv.clock = () => DateTime.utc(2026, 12, 24);
      expect((await _install(tv, profile)).failure, isNull);
      tv.clock = () => DateTime.utc(2027, 1, 2);
      expect((await _install(tv, profile)).failure, isNotNull);
    });

    test('un paquete tocado después de firmarlo no entra', () async {
      final tv = await readyTv();
      final signed = unzip(signPackage(sampleBytes, sdk.profile(testKey)));
      final installer = installerFor(tv);
      Future<InstallReport> install(List<PackageFile> files) async => installer.install(sample, zip(files), await installer.readDetails());
      final changed = [for (final file in signed) file.name == 'index.html' ? (name: file.name, content: Uint8List(1)) : file];
      expect((await install(changed)).log, contains('<-4>'));
      expect((await install([...signed, (name: 'otro.js', content: Uint8List(1))])).log, contains('<-5>'));
    });
  });

  group('una tele de 2023 o posterior', () {
    test('no se fía de la firma de casa', () async {
      final tv = await readyTv(tizen: '7.0');
      expect((await _install(tv, sdk.profile(testKey))).failure, InstallFailure.untrusted);
      expect(tv.apps, isEmpty);
    });

    test('instala con los certificados de una cuenta de Samsung', () async {
      final tv = await readyTv(tizen: '8.0');
      final samsung = await startSamsung(tv);
      final wallet = Wallet(key: testKey);
      final certificates = SamsungCertificates(server: samsung.address, issuers: samsung.issuers);
      final report = await _install(tv, await wallet.renew(tv.deviceId, login, certificates, DateTime.now()));
      expect(report.failure, isNull, reason: report.log);
    });

    test('dice si es por su reloj, por no tener internet o por ser un certificado de otra tele', () async {
      final tv = await readyTv(tizen: '7.0');
      final samsung = await startSamsung(tv);
      final certificates = SamsungCertificates(server: samsung.address, issuers: samsung.issuers);
      final profile = await Wallet(key: testKey).renew(tv.deviceId, login, certificates, DateTime.now());

      tv.clock = () => DateTime.now().subtract(const Duration(days: 30));
      expect((await _install(tv, profile)).failure, InstallFailure.tooSoon);
      tv.clock = () => DateTime.now().add(const Duration(days: 800));
      expect((await _install(tv, profile)).failure, InstallFailure.expired);
      tv
        ..clock = DateTime.now
        ..hasInternet = false;
      expect((await _install(tv, profile)).failure, InstallFailure.unverified);
      tv.hasInternet = true;
      final forOther = await Wallet(key: testKey).renew('OTRATELE12345', login, certificates, DateTime.now());
      expect((await _install(tv, forOther)).failure, isNotNull);
      expect((await _install(tv, profile)).failure, isNull);
    });
  });

  test('si la app la instaló otro móvil, hay que quitarla antes', () async {
    final tv = await readyTv();
    expect((await _install(tv, sdk.profile(RsaKey.generate(seed: Uint8List(32)..[0] = 1)))).failure, isNull);

    final profile = sdk.profile(testKey);
    expect((await _install(tv, profile)).failure, InstallFailure.otherAuthor);
    expect(await installerFor(tv).remove(sample.appId), isTrue);
    expect(tv.apps, isEmpty);
    expect((await _install(tv, profile)).failure, isNull);
  });

  test('si la tele tiene reservado el identificador, con otro sí entra', () async {
    final tv = await readyTv();
    tv.blocked.add('AbCdEf0123');
    final profile = sdk.profile(testKey);
    expect((await _install(tv, profile)).failure, InstallFailure.blocked);
    final other = sample.withPackage('ZyXwVu9876');
    final installer = installerFor(tv);
    final report = await installer.install(other, signPackage(other.bytes, profile), await installer.readDetails());
    expect(report.failure, isNull, reason: report.log);
    expect(await installer.installedVersion('ZyXwVu9876.Muestra'), '1.2.3');
  });

  test('entiende el identificador aunque la tele escriba antes un aviso', () async {
    final tv = await readyTv(tizen: '8.0');
    tv.warning = 'Failed open device: Operation not permitted\n';
    expect((await installerFor(tv).readDetails()).id, tv.deviceId);
  });

  test('avisa si a la tele no le cabe', () async {
    final tv = await readyTv();
    tv.hasSpace = false;
    expect((await _install(tv, sdk.profile(testKey))).failure, InstallFailure.noSpace);
  });

  test('aguanta que la tele cierre conexiones recién abiertas', () async {
    final tv = await readyTv();
    tv.dropsNext = 2;
    expect((await installerFor(tv).readDetails()).id, tv.deviceId);
  });

  test('si se corta a medias no lo da por hecho', () async {
    final tv = await readyTv();
    tv.stepTime = const Duration(milliseconds: 200);
    Future<void>? restarting;
    // En cuanto la tele dice que va por la mitad.
    void cut(double progress) => progress > 0.5 ? restarting ??= tv.restart() : null;
    await expectLater(_install(tv, sdk.profile(testKey), onProgress: cut), failsWith(TvProblem.lost));
    expect(tv.apps, isEmpty);
    await restarting;
  });

  test('da igual cómo se despida la tele: lo que ha dicho es lo que cuenta', () async {
    for (final goodbye in FakeGoodbye.values) {
      final tv = await readyTv();
      tv.goodbye = goodbye;
      expect((await _install(tv, sdk.profile(testKey))).failure, isNull, reason: goodbye.name);
      expect(tv.apps.keys, [sample.appId], reason: goodbye.name);
      final other = sdk.profile(RsaKey.generate(seed: Uint8List(32)..[0] = 1));
      expect((await _install(tv, other)).failure, InstallFailure.otherAuthor, reason: goodbye.name);
    }
  });

  group('comprobar si atiende', () {
    test('sin reiniciar, no escucha nadie', () async {
      // Un puerto que se acaba de quedar libre.
      final free = await FakeTv.start();
      final port = free.infoPort;
      await free.stop();
      await expectLater(TvInstaller('127.0.0.1', port: port).check(), failsWith(TvProblem.notListening));
    });

    test('con otra dirección escrita, cuelga', () async {
      final tv = await FakeTv.start();
      addTearDown(tv.stop);
      tv.writeAddress('192.168.1.99');
      await tv.restart();
      await expectLater(installerFor(tv).check(), failsWith(TvProblem.rejected));
    });

    test('con todo bien, atiende', () async {
      final tv = await readyTv();
      await installerFor(tv).check();
    });
  });

  test('la tele de mentira se puede quitar mientras se reinicia, y no queda nada escuchando', () async {
    final tv = await readyTv();
    final restarting = tv.restart(time: const Duration(milliseconds: 20));
    await tv.stop();
    await restarting;
    await expectLater(installerFor(tv).check(), failsWith(TvProblem.notListening));
  });

  test('no copia fuera de la carpeta que deja la tele', () async {
    final tv = await readyTv();
    final connection = await SdbConnection.open('127.0.0.1', port: tv.installPort);
    addTearDown(connection.close);
    await expectLater(connection.push(Uint8List(10), '/etc/passwd'), failsWith(TvProblem.refused));
  });
}
