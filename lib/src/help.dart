import 'package:flutter/material.dart';

import 'copy.dart';
import 'guide.dart';
import 'screen_copy.dart';
import 'theme.dart';
import 'widgets/buttons.dart';

/// La versión del instalador. Un test comprueba que es la de `pubspec.yaml`.
const installerVersion = '1.0.0';

/// Qué hace la app con los datos de quien la usa.
final _privacy = Uri.https('github.com', '/cer0Labs/StreamPocketTV-samsung/blob/main/PRIVACY.md');

/// La ayuda: siempre las mismas cuatro cosas, en el mismo sitio y con palabras normales. Lo técnico va aparte, para quien ayude.
Future<void> showHelp(
  BuildContext context, {
  required Guide guide,
  required Copy copy,
  required void Function(String text) onRead,
  required VoidCallback onLeave,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => _Help(guide: guide, copy: copy, onRead: onRead, onLeave: onLeave),
);

/// Pide ayuda a alguien por donde quiera: un mensaje, el correo… Solo dice en qué paso está.
Future<void> askForHelp(Guide guide, Copy copy) =>
    guide.phone.share(copy.fixed('share', {'app': 'StreamPocketTV', 'title': copyFor(guide, copy).title}));

enum _Page { menu, more, data }

class _Help extends StatefulWidget {
  const _Help({required this.guide, required this.copy, required this.onRead, required this.onLeave});

  final Guide guide;
  final Copy copy;
  final void Function(String text) onRead;
  final VoidCallback onLeave;

  @override
  State<_Help> createState() => _HelpState();
}

class _HelpState extends State<_Help> {
  static final _sizes = Sizes.forHeight(800);
  _Page _page = _Page.menu;

  Copy get _copy => widget.copy;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    // Por debajo puede tener los botones del móvil.
    padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.paddingOf(context).bottom),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: switch (_page) {
        _Page.menu => _menu(),
        _Page.more => _more(),
        _Page.data => _data(),
      },
    ),
  );

  Widget _title(String text) => Semantics(header: true, child: Text(text, style: _sizes.titleStyle));

  List<Widget> _menu() {
    final text = copyFor(widget.guide, _copy);
    void close() => Navigator.of(context).pop();
    return [
      _title(_copy.fixed('helpTitle')),
      const SizedBox(height: 2),
      SecondButton(
        _copy.fixed('helpMore'),
        sizes: _sizes,
        icon: Icons.record_voice_over_rounded,
        onPressed: () {
          setState(() => _page = _Page.more);
          widget.onRead('${text.aloud} ${text.more}');
        },
      ),
      SecondButton(
        _copy.fixed('helpShare'),
        sizes: _sizes,
        icon: Icons.forum_rounded,
        onPressed: () {
          close();
          askForHelp(widget.guide, _copy).ignore();
        },
      ),
      SecondButton(
        _copy.fixed('helpRestart'),
        sizes: _sizes,
        icon: Icons.replay_rounded,
        onPressed: () {
          close();
          widget.guide.restart();
        },
      ),
      SecondButton(
        _copy.fixed('helpLeave'),
        sizes: _sizes,
        icon: Icons.bedtime_rounded,
        onPressed: () {
          close();
          widget.onLeave();
        },
      ),
      _small(_copy.fixed('helpData'), () => setState(() => _page = _Page.data)),
      _small(_copy.fixed('helpAbout'), _about),
    ];
  }

  Widget _small(String text, VoidCallback onPressed) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: Palette.softInk,
      minimumSize: const Size.fromHeight(52),
      textStyle: const TextStyle(fontFamily: 'Roboto', fontSize: 18, decoration: TextDecoration.underline),
    ),
    child: Text(text, textAlign: TextAlign.center),
  );

  List<Widget> _more() {
    final text = copyFor(widget.guide, _copy);
    return [
      _title(text.title),
      Text(text.aloud, style: _sizes.bodyStyle),
      if (text.more.isNotEmpty) Text(text.more, style: _sizes.bodyStyle),
      const SizedBox(height: 4),
      MainButton(_copy.fixed('understood'), sizes: _sizes, onPressed: () => Navigator.of(context).pop()),
    ];
  }

  List<Widget> _data() {
    final data = helpData(widget.guide);
    return [
      _title(_copy.fixed('helpData')),
      Text(_copy.fixed('helpDataBody'), style: _sizes.bodyStyle),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Palette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Palette.line),
        ),
        child: SelectableText(
          data,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 15, height: 1.4, color: Palette.ink),
        ),
      ),
      SecondButton(
        _copy.fixed('copyData'),
        sizes: _sizes,
        icon: Icons.share_rounded,
        onPressed: () => widget.guide.phone.share(data).ignore(),
      ),
      MainButton(_copy.fixed('close'), sizes: _sizes, onPressed: () => Navigator.of(context).pop()),
    ];
  }

  void _about() {
    showAboutDialog(
      context: context,
      applicationName: 'StreamPocketTV',
      applicationVersion: installerVersion,
      applicationIcon: Image.asset('assets/images/logo.png', width: 64, height: 64),
      children: [
        Text(_copy.fixed('aboutBody', {'app': 'StreamPocketTV'}), style: const TextStyle(fontSize: 18, height: 1.35, letterSpacing: 0)),
        _small(_copy.fixed('aboutPrivacy'), () => widget.guide.phone.openPage(_privacy).ignore()),
      ],
    );
  }
}

/// Lo que necesita saber quien ayude. No lleva claves, ni la cuenta de Samsung, ni el identificador de la tele.
String helpData(Guide guide) {
  final tv = guide.tv;
  return [
    'StreamPocketTV installer $installerVersion',
    'screen: ${guide.screen.name}',
    if (guide.version.isNotEmpty) 'app: ${guide.version}',
    if (tv != null) ...[
      'tv: ${tv.model} (${tv.year ?? '?'})${guide.tizen.isEmpty ? '' : ', Tizen ${guide.tizen}'}',
      'tv address: ${tv.host}, ${tv.isAwake ? 'on' : 'standby'}',
      'developer mode: ${tv.isDeveloperOn ? 'on' : 'off'}, ${tv.developerHost.isEmpty ? '-' : tv.developerHost}',
    ],
    if (guide.address.isNotEmpty) 'phone address: ${guide.address}',
    'remote: ${guide.usesPhone ? 'yes' : 'no'}',
    if (guide.lastProblem.isNotEmpty) 'last problem: ${guide.lastProblem}',
    '',
    guide.diary,
  ].join('\n');
}
