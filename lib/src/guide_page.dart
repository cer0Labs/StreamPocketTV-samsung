import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:samsung_tv/samsung_tv.dart';

import 'copy.dart';
import 'drawings/scene.dart';
import 'guide.dart';
import 'help.dart';
import 'samsung_page.dart';
import 'screen_copy.dart';
import 'screens.dart';
import 'theme.dart';
import 'voice.dart';
import 'widgets/buttons.dart';
import 'widgets/cards.dart';
import 'widgets/countdown.dart';
import 'widgets/number_boxes.dart';
import 'widgets/step_page.dart';

/// La única página de la app: enseña la pantalla en la que está la guía.
class GuidePage extends StatefulWidget {
  const GuidePage({super.key, required this.guide, required this.copy, required this.voice});

  final Guide guide;
  final Copy copy;
  final Voice voice;

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> with WidgetsBindingObserver {
  Guide get _guide => widget.guide;
  Copy get _copy => widget.copy.forTv(_guide.tv?.language ?? '');

  /// Lo que se está viendo, para notar los cambios: la pantalla y, en las de las casillas, cuál toca.
  (Screen, int)? _seen;

  /// Si acaba de tocar un botón: entonces el cambio no le pilla por sorpresa.
  bool _hasTapped = false;

  /// Mientras corre, la pantalla acaba de cambiar y no se hace caso a los toques: quien toca dos veces, o justo cuando cambia, no
  /// quería darle al botón que ha salido debajo del dedo.
  Timer? _fresh;
  bool _isLeaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _guide.addListener(_changed);
    _guide.open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _guide.removeListener(_changed);
    _fresh?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _guide.resumed();
  }

  void _changed() {
    final screen = _guide.screen;
    final seen = (screen, screen == Screen.boxWithPhone || screen == Screen.boxByHand ? _guide.box : 0);
    if (seen == _seen) return;
    _seen = seen;
    _fresh?.cancel();
    _fresh = Timer(const Duration(milliseconds: 600), () => _fresh = null);
    widget.voice.read(copyFor(_guide, _copy).aloud);
    // Quien está mirando la tele nota en la mano que el móvil ha pasado a otra cosa.
    if (!_hasTapped && screen.turn != Turn.wait) unawaited(HapticFeedback.heavyImpact());
    _hasTapped = false;
    // La sesión de Samsung ya no hace falta, o es de una cuenta que no sirve: que no se quede en el móvil.
    if (const {Screen.waiting, Screen.installing, Screen.accountRefused, Screen.noEmail, Screen.done}.contains(screen)) {
      unawaited(SamsungPage.forget().then((_) {}, onError: (_) {}));
    }
  }

  void _answer(int button) {
    if (_fresh != null) return;
    _hasTapped = true;
    unawaited(HapticFeedback.selectionClick());
    switch ((_guide.screen, button)) {
      case (Screen.account || Screen.noAccount, 0):
        unawaited(_openSamsung());
      case (
        Screen.trouble ||
            Screen.updateTv ||
            Screen.otherWay ||
            Screen.noWindow ||
            Screen.notFoundRestart ||
            Screen.tvClock ||
            Screen.tvOffline,
        1,
      ):
        unawaited(askForHelp(_guide, _copy));
      case (Screen.done || Screen.upToDate || Screen.tooOld, 0) || (Screen.anotherDay, _) || (Screen.numberChanged || Screen.oldCopy, 1):
        _close();
      case (Screen.newVersion, 1) when !_guide.hasUnfinished:
        _close();
      default:
        _guide.answer(button);
    }
  }

  Future<void> _openSamsung() async {
    final result = await Navigator.of(context).push<SignInResult>(
      MaterialPageRoute(
        builder: (_) => SamsungPage(copy: _copy, phone: _guide.phone),
      ),
    );
    await _guide.signedIn(result ?? const SignInCancelled());
  }

  /// Cierra la app. Un iPhone no deja que una app se cierre sola: ahí se dice que ya se puede salir.
  void _close() => _guide.phone.isIPhone ? _guide.leave() : unawaited(SystemNavigator.pop());

  /// El botón de atrás del móvil.
  void _back() {
    _hasTapped = true;
    if (_guide.back()) return;
    _guide.screen.phase == 0 || _guide.screen == Screen.done ? _close() : unawaited(_askToLeave());
  }

  Future<void> _askToLeave() async {
    if (_isLeaving) return;
    _isLeaving = true;
    final leaves = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final sizes = Sizes.forHeight(800);
        return SingleChildScrollView(
          // Por debajo puede tener los botones del móvil.
          padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Text(_copy.fixed('leaveTitle'), style: sizes.titleStyle),
              Text(_copy.fixed('leaveBody'), style: sizes.bodyStyle),
              MainButton(_copy.fixed('leaveStay'), sizes: sizes, onPressed: () => Navigator.of(context).pop(false)),
              SecondButton(_copy.fixed('leaveGo'), sizes: sizes, onPressed: () => Navigator.of(context).pop(true)),
            ],
          ),
        );
      },
    );
    _isLeaving = false;
    if (leaves ?? false) _close();
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([_guide, widget.voice]),
        builder: (context, _) => AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280),
          child: KeyedSubtree(key: ValueKey(_seen), child: _page()),
        ),
      ),
    ),
  );

  Widget _page() {
    final screen = _guide.screen;
    final text = copyFor(_guide, _copy);
    // En estas, lo que hay que ver son las tarjetas o los números.
    const plain = {Screen.found, Screen.several, Screen.whichHome, Screen.wrongNumber};
    // Un iPhone no deja abrir los ajustes de la wifi.
    final hidden = _guide.phone.isIPhone ? const {Screen.noWifi: 0, Screen.lostWifi: 0, Screen.notFoundWifi: 1}[screen] : null;
    final extra = _extra(screen);
    return StepPage(
      title: text.title,
      body: text.body,
      turn: screen.turn,
      turnText: switch (screen.turn) {
        Turn.tv => _copy.fixed('lookAtTv'),
        Turn.wait => _copy.fixed('wait'),
        Turn.phone => '',
      },
      phase: screen.phase == 0 ? null : screen.phase,
      phaseText: screen.phase == 0 ? '' : _copy.fixed('phase${screen.phase}'),
      bar: _bar(text),
      moreText: _copy.fixed('more'),
      isDrawingExtra: extra is NumberBoxes || extra is Countdown,
      drawingShape: Scene.shapeOf(screen),
      drawing: plain.contains(screen)
          ? null
          : DrawingFrame(
              label: _copy.fixed('drawing'),
              child: Scene(guide: _guide, copy: _copy),
            ),
      extra: extra,
      buttons: [
        for (final (index, label) in text.buttons.indexed)
          if (label.isNotEmpty && index != hidden)
            (sizes) => index == 0
                ? MainButton(label, sizes: sizes, onPressed: () => _answer(0))
                : SecondButton(label, sizes: sizes, onPressed: () => _answer(index)),
      ],
    );
  }

  Widget? _extra(Screen screen) => switch (screen) {
    Screen.found => TvCard(tv: _guide.tvs.first, copy: _copy),
    Screen.several => Column(
      spacing: 12,
      children: [for (final tv in _guide.tvs) TvCard(tv: tv, copy: _copy, onPressed: () => _pick(() => _guide.pick(tv)))],
    ),
    Screen.whichHome => Column(
      spacing: 12,
      children: [
        for (final kind in HomeKind.values) HomeCard(kind: kind, copy: _copy, onPressed: () => _pick(() => _guide.pickHome(kind))),
      ],
    ),
    Screen.boxWithPhone || Screen.boxByHand => NumberBoxes(parts: _guide.addressParts, lit: _guide.box),
    Screen.compare => NumberBoxes(parts: _guide.addressParts),
    Screen.wrongNumber => Column(
      spacing: 10,
      children: [
        NumberBoxes(title: _copy.fixed('inTheTv'), parts: _guide.tvParts, wrong: _guide.wrong),
        NumberBoxes(title: _copy.fixed('mustBe'), parts: _guide.addressParts),
      ],
    ),
    Screen.installing => _Progress(_guide.progress),
    _ when _guide.until != null => Countdown(until: _guide.until!, text: (time) => _copy.fixed('countdown', {'time': time})),
    _ => null,
  };

  void _pick(VoidCallback choose) {
    if (_fresh != null) return;
    _hasTapped = true;
    unawaited(HapticFeedback.selectionClick());
    choose();
  }

  /// La barra de arriba. Escuchar y ayuda están siempre, y siempre en el mismo sitio.
  Widget _bar(ScreenCopy text) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Row(
      children: [
        if (_guide.canGoBack)
          IconButton(
            tooltip: _copy.fixed('back'),
            iconSize: 32,
            constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
            icon: const Icon(Icons.arrow_back_rounded, color: Palette.action),
            onPressed: _back,
          ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            // Con palabras largas y letra grande, encogen un poco en vez de salirse.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                spacing: 8,
                children: [
                  if (widget.voice.isAvailable)
                    BarButton(
                      widget.voice.isOn ? _copy.fixed('stop') : _copy.fixed('listen'),
                      icon: widget.voice.isOn ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      isOn: widget.voice.isOn,
                      onPressed: () => widget.voice.toggle(text.aloud),
                    ),
                  BarButton(
                    _copy.fixed('help'),
                    icon: Icons.help_rounded,
                    onPressed: () => unawaited(showHelp(context, guide: _guide, copy: _copy, onRead: widget.voice.read, onLeave: _close)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Lo que lleva instalado: una barra gruesa que se llena.
class _Progress extends StatelessWidget {
  const _Progress(this.value);

  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: LinearProgressIndicator(value: value, minHeight: 28, color: Palette.action, backgroundColor: Palette.line),
  );
}
