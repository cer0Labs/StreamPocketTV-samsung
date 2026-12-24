import 'dart:math';

import 'package:flutter/material.dart';
import 'package:samsung_tv/samsung_tv.dart';

import '../copy.dart';
import '../guide.dart';
import '../screens.dart';
import '../theme.dart';
import 'glow.dart';
import 'remote.dart';
import 'tv.dart';
import 'tv_screens.dart';

/// El dibujo de la pantalla en la que está la guía: lo que se verá en la tele y, al lado, el mando con la tecla que hay que pulsar.
class Scene extends StatelessWidget {
  const Scene({super.key, required this.guide, required this.copy});

  final Guide guide;
  final Copy copy;

  /// Lo alto que puede ser el dibujo de [screen], comparado con su ancho.
  static double shapeOf(Screen screen) => switch (screen) {
    Screen.typing || Screen.opening || Screen.writing || Screen.preparing || Screen.waiting || Screen.installing => 0.82,
    Screen.done || Screen.upToDate => 0.74,
    _ when _signs.containsKey(screen) => 0.62,
    _ => 0.72,
  };

  /// Las que se explican con un dibujo sencillo, porque lo que pasa no se ve en la tele.
  static const _signs = {
    Screen.leave: Icons.waving_hand_rounded,
    Screen.askNetwork: Icons.touch_app_rounded,
    Screen.networkDenied: Icons.settings_rounded,
    Screen.noWifi: Icons.wifi_rounded,
    Screen.notFoundWifi: Icons.wifi_rounded,
    Screen.lostWifi: Icons.wifi_rounded,
    Screen.vpn: Icons.vpn_lock_rounded,
    Screen.tooOld: Icons.tv_off_rounded,
    Screen.unplug: Icons.power_rounded,
    Screen.updateTv: Icons.system_update_alt_rounded,
    Screen.account: Icons.account_circle_rounded,
    Screen.noAccount: Icons.account_circle_rounded,
    Screen.accountRefused: Icons.account_circle_rounded,
    Screen.noEmail: Icons.mail_rounded,
    Screen.tooManyTries: Icons.schedule_rounded,
    Screen.samsungDown: Icons.schedule_rounded,
    Screen.phoneOffline: Icons.wifi_off_rounded,
    Screen.tvOffline: Icons.wifi_off_rounded,
    Screen.tvClock: Icons.more_time_rounded,
    Screen.noSpace: Icons.delete_sweep_rounded,
    Screen.oldCopy: Icons.sync_rounded,
    Screen.appGone: Icons.refresh_rounded,
    Screen.trouble: Icons.refresh_rounded,
    Screen.otherWay: Icons.thumb_up_alt_rounded,
    Screen.allowDenied: Icons.thumb_up_alt_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final screen = guide.screen;
    if (_signs[screen] case final icon?) return _Sign(icon);
    // Mientras se espera, el dibujo no para: se ve que la app sigue viva.
    return Glow(
      beats: screen.turn == Turn.wait ? 0 : 4,
      time: Duration(milliseconds: screen == Screen.turnOff ? 5000 : 1500),
      builder: (context, glow) => _draw(screen, glow),
    );
  }

  String _tv(String name) => copy.tv(name);

  /// Lo que pone arriba donde se escribe 1 2 3 4 5. En el menú antiguo es la misma página de las apps.
  String get _appsTitle => _tv(guide.home == HomeKind.tile ? 'apps' : 'settings');

  Widget _draw(Screen screen, double glow) => switch (screen) {
    Screen.welcome || Screen.resume || Screen.newVersion => _Pair(
      tv: const InstalledScreen(name: 'StreamPocketTV'),
      glow: glow,
    ),
    Screen.searching || Screen.looking || Screen.checking || Screen.busy => _Waves(glow: glow),
    Screen.notFoundOn ||
    Screen.notFoundRestart ||
    Screen.turnOnTv ||
    Screen.stillBlack ||
    Screen.onlyAsleep ||
    Screen.lostTv => _Pair(tv: const BlackScreen(), button: RemoteButton.power, glow: glow),
    Screen.allow || Screen.allowAgain => _Pair(
      tv: AllowScreen(name: TvRemote.name, allow: _tv('allow'), deny: _tv('deny'), close: _tv('close'), glow: glow),
      button: RemoteButton.ok,
      glow: glow,
    ),
    Screen.opening => _Phone(tv: _bottom(0), glow: glow),
    Screen.seeSettings => _Alone(_bottom(glow)),
    Screen.pressHome => _Pair(tv: _home(guide.home, 0, isLit: false), button: RemoteButton.home, glow: glow),
    Screen.chooseApps => _Pair(
      tv: _home(guide.home, glow),
      button: guide.home == HomeKind.tile ? RemoteButton.ok : RemoteButton.right,
      glow: glow,
    ),
    // Primero hacia abajo, y luego una hacia arriba.
    Screen.chooseSettings => _Pair(tv: _bottom(glow), button: RemoteButton.down, glow: glow),
    Screen.typing => _Phone(
      tv: AppsSettingsScreen(title: _appsTitle, typed: (glow * 6).floor().clamp(0, 5), done: _tv('done')),
      glow: glow,
    ),
    Screen.showNumbers => _Pair(
      tv: AppsSettingsScreen(title: _appsTitle, typed: 0, done: _tv('done')),
      button: RemoteButton.numbers,
      glow: glow,
    ),
    Screen.typeCode => _Pair(
      tv: AppsSettingsScreen(title: _appsTitle, typed: 5, done: _tv('done'), glow: glow),
      button: RemoteButton.ok,
      glow: glow,
    ),
    Screen.window => _Alone(_popup(isBlank: true)),
    Screen.writing => _Phone(
      tv: _popup(isOn: true, litBox: guide.box, upTo: guide.box),
      glow: glow,
    ),
    Screen.chooseOn => _Pair(
      tv: _popup(lit: {PopupPart.on}, glow: glow),
      button: RemoteButton.ok,
      glow: glow,
    ),
    Screen.boxWithPhone || Screen.boxByHand => _Pair(
      tv: _popup(isOn: true, litBox: guide.box, upTo: guide.box - 1, glow: glow),
      button: screen == Screen.boxByHand
          ? RemoteButton.numbers
          : guide.box == 0
          ? RemoteButton.left
          : RemoteButton.right,
      glow: glow,
    ),
    Screen.compare => _Alone(_popup(isOn: true, upTo: 3, lit: {if (guide.isFilledByPhone) PopupPart.accept})),
    Screen.pressAccept => _Pair(
      tv: _popup(isOn: true, upTo: 3, lit: {PopupPart.accept}, glow: glow),
      button: RemoteButton.ok,
      glow: glow,
    ),
    Screen.secondNotice ||
    Screen.halfDone => _Alone(InfoPopup(title: _tv('settings'), information: _tv('information'), close: _tv('close'), glow: glow)),
    Screen.notSaved || Screen.noWindow => _Alone(_popup(isBlank: true)),
    Screen.numberChanged => _Alone(_popup(isOn: true, isWrong: true)),
    Screen.turnOff => _Pair(
      // Se ve encendida, se pone negra y salen las letras: ahí se suelta, y así se queda el dibujo al pararse.
      tv: glow < 0.12
          ? _home(HomeKind.words, 0, isLit: false)
          : glow < 0.34
          ? const BlackScreen()
          : const StartingScreen(),
      button: RemoteButton.power,
      isHeld: true,
      glow: glow,
    ),
    Screen.startingUp => _Alone(StartingScreen(opacity: 0.35 + 0.65 * (1 - (glow * 2 - 1).abs()))),
    Screen.preparing || Screen.waiting || Screen.installing => _Phone(
      tv: const InstalledScreen(name: 'StreamPocketTV'),
      glow: glow,
    ),
    Screen.howToDelete => _Pair(
      tv: AppsSettingsScreen(title: _tv('settings'), delete: _tv('delete'), glow: glow),
      button: RemoteButton.down,
      glow: glow,
    ),
    Screen.done || Screen.upToDate => const _Celebration(),
    Screen.anotherDay => _Alone(_find(glow)),
    // Las demás llevan un dibujo sencillo, o no llevan ninguno.
    _ => const SizedBox.shrink(),
  };

  Widget _home(HomeKind kind, double glow, {bool isLit = true}) =>
      HomeScreen(kind: kind, apps: _tv('apps'), forYou: _tv('forYou'), live: _tv('live'), glow: glow, isLit: isLit);

  Widget _bottom(double glow) => AppsBottomScreen(settings: _tv('settings'), appSettings: _tv('appSettings'), glow: glow);

  Widget _find(double glow) => FindAppScreen(title: _tv('apps'), name: 'StreamPocketTV', glow: glow);

  /// La ventana, con las casillas rellenas hasta [upTo]. Con [isWrong], como está ahora en la tele.
  Widget _popup({
    bool isOn = false,
    bool isBlank = false,
    bool isWrong = false,
    int upTo = -1,
    int? litBox,
    Set<PopupPart> lit = const {},
    double glow = Glow.rest,
  }) => DeveloperPopup(
    title: _tv('settings'),
    accept: _tv('accept'),
    cancel: _tv('cancel'),
    isOn: isOn,
    address: isWrong ? guide.tvParts : [for (final (index, part) in guide.addressParts.indexed) !isBlank && index <= upTo ? part : '0'],
    wrong: isWrong ? guide.wrong : const [false, false, false, false],
    lit: isBlank ? const {PopupPart.on} : lit,
    litBox: litBox,
    glow: glow,
  );
}

/// La tele sola, lo más grande que quepa.
class _Alone extends StatelessWidget {
  const _Alone(this.tv);

  final Widget tv;

  @override
  Widget build(BuildContext context) => TvSet(child: tv);
}

/// La tele y, a su lado, el mando con la tecla que toca.
class _Pair extends StatelessWidget {
  const _Pair({required this.tv, required this.glow, this.button, this.isHeld = false});

  final Widget tv;
  final RemoteButton? button;
  final bool isHeld;
  final double glow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      // El mando se ve entero hasta las teclas de abajo, y nunca le quita a la tele más de un tercio.
      final width = min(space.maxWidth * 0.27, space.maxHeight * 0.42);
      final height = min(space.maxHeight, width * 2.5);
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(child: TvSet(child: tv)),
          const SizedBox(width: 14),
          CustomPaint(
            size: Size(width, height),
            painter: RemotePainter(button: button, glow: glow, isHeld: isHeld),
          ),
        ],
      );
    },
  );
}

/// El móvil mandando algo a la tele.
class _Phone extends StatelessWidget {
  const _Phone({required this.tv, required this.glow});

  final Widget tv;
  final double glow;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(child: TvSet(child: tv)),
      const SizedBox(height: 8),
      SizedBox(
        height: 46,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.smartphone_rounded, size: 42, color: Colors.white),
            const SizedBox(width: 10),
            // Los puntos van del móvil a la tele.
            for (var i = 0; i < 5; i++)
              Container(
                width: 11,
                height: 11,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color.lerp(const Color(0xFF4B5061), Palette.lavender, (1 - ((glow * 5 - i).abs() / 1.6)).clamp(0, 1)),
                ),
              ),
            const SizedBox(width: 10),
            const Icon(Icons.tv_rounded, size: 42, color: Colors.white),
          ],
        ),
      ),
    ],
  );
}

/// El móvil buscando: ondas alrededor de una tele.
class _Waves extends StatelessWidget {
  const _Waves({required this.glow});

  final double glow;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _WavesPainter(glow),
    child: const Center(child: Icon(Icons.tv_rounded, size: 84, color: Colors.white)),
  );
}

class _WavesPainter extends CustomPainter {
  const _WavesPainter(this.glow);

  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final far = size.shortestSide / 2;
    for (var i = 0; i < 3; i++) {
      final wave = (glow + i / 3) % 1;
      canvas.drawCircle(
        center,
        58 + (far - 58) * wave,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = Color.lerp(Palette.mint, Palette.lavender, wave)!.withValues(alpha: (1 - wave) * 0.9),
      );
    }
  }

  @override
  bool shouldRepaint(_WavesPainter old) => old.glow != glow;
}

/// Un dibujo sencillo en grande, para lo que no pasa en la tele.
class _Sign extends StatelessWidget {
  const _Sign(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => FittedBox(
    child: Container(
      width: 190,
      height: 190,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: Palette.brand),
      child: Icon(icon, size: 112, color: Palette.navy),
    ),
  );
}

/// La app abierta en la tele, con una marca de «hecho».
class _Celebration extends StatelessWidget {
  const _Celebration();

  @override
  Widget build(BuildContext context) => FittedBox(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned.fill(child: CustomPaint(painter: _ConfettiPainter())),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 54, vertical: 34),
          child: TvSet(child: InstalledScreen(name: 'StreamPocketTV')),
        ),
        Positioned(
          right: 26,
          top: 8,
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: const Color(0xFF1E9E5A),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 6),
            ),
            child: const Icon(Icons.check_rounded, size: 66, color: Colors.white),
          ),
        ),
      ],
    ),
  );
}

/// Confeti alrededor de la tele. Está quieto: lo que se mueve distrae de lo que hay que leer.
class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [Palette.mint, Palette.lavender, Color(0xFFFFD35A), Palette.sky, Color(0xFFFF8FA3)];
    final random = Random(7);
    for (var i = 0; i < 46; i++) {
      canvas.save();
      canvas.translate(random.nextDouble() * size.width, random.nextDouble() * size.height);
      canvas.rotate(random.nextDouble() * pi);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 18, height: 9), const Radius.circular(3)),
        Paint()..color = colors[i % colors.length],
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => false;
}
