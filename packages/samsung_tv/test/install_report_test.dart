import 'package:samsung_tv/src/install_report.dart';
import 'package:test/test.dart';

/// Lo que han contestado teles de verdad, recogido por quienes hicieron Apps2Samsung (MIT) en sus propios tests.
const _answers = {
  'app_id[Pkg.App] installing[100]\nspend time for pkgcmd is [1520]ms': null,
  'app_id[Pkg.App] install failed[118]\ncmd_ret:0': InstallFailure.otherAuthor,
  'install failed[118, -12]': InstallFailure.otherAuthor,
  'install failed[118012]': InstallFailure.otherAuthor,
  'install failed[118011]': InstallFailure.otherAuthor,
  'app_id[Pkg.App] install start app_id[Pkg.App] installing[8] install failed[118, -11], reason: Author certificate not match :':
      InstallFailure.otherAuthor,
  'install failed[118, -12], reason: Check certificate error : :Package with the same id and different certificate has been already installed':
      InstallFailure.otherAuthor,
  'install failed[118, -12], reason: Check certificate error : :Invalid certificate chain in signature.:<-3>': InstallFailure.untrusted,
  'install failed[118, -12], reason: Check certificate error : :Invalid file reference. An unsinged file was found.:<-5>':
      InstallFailure.untrusted,
  'install failed[118, -12], reason: Check certificate error : :Device unique ID mismatch.:<-32>': InstallFailure.untrusted,
  'install failed[118, -12], reason: Check certificate error : :Invalid format of certificate in signature.:<-2>':
      InstallFailure.unverified,
  'install failed[118, -12], reason: Check certificate error : :Something new.:<-9>\nspend time for wascmd is [3205]ms':
      InstallFailure.untrusted,
  'install failed[118, -12], reason: Check certificate error : :Certificate in signature is not valid yet.:<-7>': InstallFailure.tooSoon,
  'install failed[118, -12], reason: Check certificate error : :Certificate in signature is expired.:<-6>': InstallFailure.expired,
  'app_id[Pkg.App] download failed[116]': InstallFailure.noSpace,
  'DOWNLOAD FAILED[116]': InstallFailure.noSpace,
  'app_id[Pkg.App] install failed[118, -22]': InstallFailure.blocked,
  'app_id[Pkg.App] install failed[118022]': InstallFailure.blocked,
  'install failed[118, -12], reason: Check certificate error ::Invalid format of certificate in signature.:<-2>': InstallFailure.unverified,
  'install failed[118, -4], reason: Operation not allowed : :Load archive info fail': InstallFailure.needsRestart,
  'app_id[Pkg.App] install start app_id[Pkg.App] install failed[118019]': InstallFailure.other,
  'key[end] val[fail]': InstallFailure.other,
};

void main() {
  test('entiende por qué no se ha instalado', () {
    _answers.forEach((log, failure) {
      expect(InstallReport(log).failure, failure, reason: log);
    });
    // Un «failed» de otra cosa no es un fallo al instalar.
    expect(const InstallReport('Pull skipped or failed\napp_id[Pkg.App] installing[100]').failure, isNull);
  });

  test('lee por dónde va', () {
    expect(InstallReport.percentIn('app_id[Pkg.App] installing[55]'), 55);
    expect(InstallReport.percentIn('app_id[Pkg.App] install start'), isNull);
  });

  group('listado de apps', () {
    const listing = '''
get app list...
apps count: 3
---------------------------------------------------------------------------------------------
--------------app_id                              =3201907018807-------------
--------------app_title                           =Netflix-------------
--------------app_version                         =70.23.15090-------------
--------------app_tizen_id                        =org.tizen.netflix-app-------------
---------------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------------
--------------app_id                              =-------------
--------------app_title                           =-------------
--------------app_version                         =0.1.0-------------
--------------install_date                        =2026-01-02 10:11:12-------------
--------------app_tizen_id                        =AbCdEf0123.Muestra-------------
---------------------------------------------------------------------------------------------
--------------app_tizen_id                        =Sin.Version-------------
spend time for wascmd is [82]ms
''';

    test('da la versión de cada una', () {
      final apps = {'org.tizen.netflix-app': '70.23.15090', 'AbCdEf0123.Muestra': '0.1.0', 'Sin.Version': ''};
      expect(parseAppList(listing), apps);
      expect(parseAppList(listing.replaceAll('\n', '\r\n')), apps);
    });

    test('una contestación vacía o rota no tiene ninguna', () {
      expect(parseAppList(''), isEmpty);
      expect(parseAppList('closed'), isEmpty);
      expect(parseAppList('get app list...\napps count: 0\n'), isEmpty);
    });
  });
}
