import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'copy.dart';
import 'guide.dart';
import 'guide_page.dart';
import 'phone.dart';
import 'store.dart';
import 'theme.dart';
import 'tv_app.dart';
import 'voice.dart';

/// La app: abre lo guardado y los textos del idioma del móvil, y enseña la guía.
class InstallerApp extends StatefulWidget {
  const InstallerApp({super.key, required this.phone});

  final Phone phone;

  @override
  State<InstallerApp> createState() => _InstallerAppState();
}

class _InstallerAppState extends State<InstallerApp> {
  late final _voice = Voice(widget.phone);
  Guide? _guide;
  Copy? _copy;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final copy = await Copy.load(Copy.languageFor(WidgetsBinding.instance.platformDispatcher.locale));
    final folder = await widget.phone.folder();
    final guide = Guide(
      phone: widget.phone,
      store: await Store.open(folder),
      source: TvAppSource(folder: folder),
    );
    if (!mounted) return guide.dispose();
    setState(() {
      _copy = copy;
      _guide = guide;
    });
    await _voice.prepare(copy.voice);
  }

  @override
  void dispose() {
    _guide?.dispose();
    _voice.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (guide, copy) = (_guide, _copy);
    return MaterialApp(
      title: 'StreamPocketTV',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      locale: copy == null ? null : Locale(copy.language),
      supportedLocales: [for (final language in Copy.languages) Locale(language)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: AnnotatedRegion(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        // Leer lo guardado es un instante: mientras, el mismo fondo.
        child: guide == null || copy == null ? const Scaffold() : GuidePage(guide: guide, copy: copy, voice: _voice),
      ),
    );
  }
}
