import 'dart:io';
import 'dart:typed_data';

import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:test/test.dart';

/// Un paquete pequeño, y ese mismo firmado por la herramienta original en la que se basa esta: Apps2Samsung 3.2.1.
final sampleBytes = File('test/data/muestra.wgt').readAsBytesSync();
final sampleSignedBytes = File('test/data/muestra-firmada.wgt').readAsBytesSync();
final sample = TvPackage.read(sampleBytes);

/// Siempre la misma clave, para no hacer una en cada test.
final testKey = RsaKey.generate(seed: Uint8List(32));

/// El SDK de Tizen con el que firma en su PC quien hace la app.
final sdk = FakeSdk();

/// Una tele de mentira con el modo desarrollador puesto y ya reiniciada. Se apaga al acabar el test.
Future<FakeTv> readyTv({String tizen = '6.5'}) async {
  final tv = await FakeTv.start(tizen: tizen, year: tizen.startsWith('6') ? 2022 : 2023);
  addTearDown(tv.stop);
  tv.writeAddress(InternetAddress.loopbackIPv4.address);
  await tv.restart();
  return tv;
}

/// Quien instala en [tv].
TvInstaller installerFor(FakeTv tv) {
  final installer = TvInstaller(InternetAddress.loopbackIPv4.address, port: tv.installPort);
  addTearDown(installer.close);
  return installer;
}

/// Un Samsung de mentira que da certificados, y del que se fía [tv].
Future<FakeSamsung> startSamsung([FakeTv? tv]) async {
  final samsung = await FakeSamsung.start();
  addTearDown(samsung.stop);
  tv?.samsungIssuers = samsung.issuers;
  return samsung;
}

const login = SamsungLogin(token: 'pase', userId: 'usuario', email: 'alguien@example.com');

/// Que [work] falle hablando con la tele, por [problem].
Matcher failsWith(TvProblem problem) => throwsA(isA<TvException>().having((error) => error.problem, 'problem', problem));

/// Que [work] falle pidiendo un certificado, por [problem].
Matcher samsungFailsWith(SamsungProblem problem) => throwsA(isA<SamsungException>().having((error) => error.problem, 'problem', problem));
