import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app.dart';
import 'src/phone.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['StreamPocketTV installer', 'Apps2Samsung', 'tizen-sdb'], await rootBundle.loadString('LICENSE'));
    // Lo que va dentro y Flutter no pone en su lista. Casi todo, con la misma licencia.
    final apache = await rootBundle.loadString('assets/licenses/apache-2.0.txt');
    for (final (names, owner) in const [
      (['Samsung TV developer CA certificates'], 'Copyright Samsung Electronics Co., Ltd.\nhttps://github.com/Samsung/tizen-agent-skills'),
      (['AndroidX'], 'Copyright The Android Open Source Project\nhttps://developer.android.com/jetpack/androidx'),
      (['Kotlin', 'kotlinx.coroutines'], 'Copyright JetBrains s.r.o. and Kotlin Programming Language contributors\nhttps://kotlinlang.org'),
      (['ReLinker'], 'Copyright KeepSafe Software, Inc.\nhttps://github.com/KeepSafe/ReLinker'),
    ]) {
      yield LicenseEntryWithLineBreaks(names, '$owner\n\n$apache');
    }
    yield const LicenseEntryWithLineBreaks(
      ['Material Icons'],
      'Copyright Google LLC\nhttps://github.com/google/material-design-icons\n\n'
      'Licensed under the Creative Commons Attribution 4.0 International License (CC BY 4.0).\nhttps://creativecommons.org/licenses/by/4.0/',
    );
  });
  runApp(InstallerApp(phone: DevicePhone()));
}
