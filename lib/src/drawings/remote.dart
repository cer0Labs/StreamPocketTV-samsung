import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// Las teclas del mando de Samsung que hay que saber encontrar.
enum RemoteButton { power, numbers, up, down, left, right, ok, back, home }

/// El mando de las teles Samsung de 2022 en adelante, que apenas cambia de un año a otro. [button] sale iluminada, y [glow], de 0 a
/// 1, es el momento de su latido.
class RemotePainter extends CustomPainter {
  const RemotePainter({this.button, this.glow = 0, this.isHeld = false});

  final RemoteButton? button;
  final double glow;

  /// Si la tecla hay que mantenerla apretada: el halo se va llenando.
  final bool isHeld;

  /// El trozo del mando que se dibuja: de la punta a las teclas de apps.
  static const size = Size(230, 600);

  static const _body = Color(0xFF23262F);
  static const _key = Color(0xFF3A3E4B);
  static const _mark = Color(0xFFE9ECF5);
  static const _ring = Offset(115, 213);

  static const _places = {
    RemoteButton.power: Offset(52, 46),
    RemoteButton.numbers: Offset(46, 106),
    RemoteButton.up: Offset(115, 143),
    RemoteButton.down: Offset(115, 283),
    RemoteButton.left: Offset(45, 213),
    RemoteButton.right: Offset(185, 213),
    RemoteButton.ok: _ring,
    RemoteButton.back: Offset(46, 339),
    RemoteButton.home: Offset(115, 360),
  };

  /// Dónde está [button] en el dibujo.
  static Offset placeOf(RemoteButton button) => _places[button]!;

  static double _radiusOf(RemoteButton button) => switch (button) {
    RemoteButton.ok => 48,
    RemoteButton.up || RemoteButton.down || RemoteButton.left || RemoteButton.right => 21,
    _ => 28,
  };

  @override
  void paint(Canvas canvas, Size space) {
    canvas.save();
    canvas.scale(space.width / size.width);
    final height = space.height / space.width * size.width;

    final body = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width, max(height, 640) + 60), const Radius.circular(34));
    canvas.clipRect(Rect.fromLTWH(-40, -40, size.width + 80, height + 40));
    canvas
      ..drawRRect(body, Paint()..color = _body)
      ..drawRRect(
        body.deflate(1.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFF4B5061),
      );

    final key = Paint()..color = _key;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: placeOf(RemoteButton.power), width: 54, height: 36), const Radius.circular(18)),
      key,
    );
    for (final place in const [Offset(46, 106), Offset(183, 106), Offset(46, 339), Offset(115, 360), Offset(183, 339)]) {
      canvas.drawCircle(place, 27, key);
    }
    canvas
      ..drawCircle(_ring, 92, key)
      ..drawCircle(_ring, 48, Paint()..color = const Color(0xFF2C303B))
      ..drawCircle(const Offset(115, 76), 4, Paint()..color = const Color(0xFF0C0E14));

    // Volumen y canales.
    final rocker = RRect.fromRectAndRadius(const Rect.fromLTWH(30, 405, 170, 16), const Radius.circular(8));
    canvas.drawRRect(rocker, key);
    _line(canvas, const [Offset(115, 405), Offset(115, 421)], color: _body, width: 3);
    _line(canvas, const [Offset(40, 392), Offset(54, 392)]);
    _line(canvas, const [Offset(47, 385), Offset(47, 399)]);
    _line(canvas, const [Offset(40, 435), Offset(54, 435)]);
    _line(canvas, const [Offset(176, 396), Offset(184, 388), Offset(192, 396)]);
    _line(canvas, const [Offset(176, 431), Offset(184, 439), Offset(192, 431)]);
    for (final place in const [Offset(46, 505), Offset(115, 478), Offset(183, 505), Offset(115, 540)]) {
      canvas.drawCircle(place, 25, key);
    }

    if (button case final button?) _paintGlow(canvas, button);
    _paintMarks(canvas);
    canvas.restore();
  }

  void _paintGlow(Canvas canvas, RemoteButton button) {
    final (place, radius) = (placeOf(button), _radiusOf(button));
    // Dos ondas que salen de la tecla.
    for (final start in const [0.0, 0.5]) {
      final wave = (glow + start) % 1;
      canvas.drawCircle(
        place,
        radius + 4 + wave * 26,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = Palette.mint.withValues(alpha: (1 - wave) * 0.85),
      );
    }
    canvas.drawCircle(place, radius, Paint()..color = Palette.mint);
    if (isHeld) {
      canvas.drawArc(
        Rect.fromCircle(center: place, radius: radius + 12),
        -pi / 2,
        2 * pi * min(1, glow * 1.25),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 10
          ..color = Colors.white,
      );
    }
  }

  void _paintMarks(Canvas canvas) {
    Color colorOf(RemoteButton other) => other == button ? Palette.navy : _mark;

    // Encendido: un círculo abierto por arriba, con su palito. En el mando es rojo.
    final power = placeOf(RemoteButton.power);
    final powerColor = button == RemoteButton.power ? Palette.navy : const Color(0xFFFF6B6B);
    canvas.drawArc(Rect.fromCircle(center: power, radius: 10), -pi / 3, 5 * pi / 3, false, _pen(powerColor, 3.4));
    _line(canvas, [power + const Offset(0, -13), power + const Offset(0, -2)], color: powerColor, width: 3.4);

    // Números: «123» y los cuatro puntos de colores.
    final numbers = placeOf(RemoteButton.numbers);
    _text(canvas, '123', numbers + const Offset(0, -2), colorOf(RemoteButton.numbers), 21);
    for (final (index, color) in const [Color(0xFFFF6B6B), Color(0xFF5BD68A), Color(0xFFFFD35A), Color(0xFF6FA8FF)].indexed) {
      canvas.drawCircle(
        numbers + Offset(-12.0 + index * 8, 14),
        2.8,
        Paint()..color = button == RemoteButton.numbers ? Palette.navy : color,
      );
    }

    // Micrófono.
    const voice = Offset(183, 106);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: voice + const Offset(0, -4), width: 10, height: 18), const Radius.circular(5)),
      _pen(_mark, 2.4),
    );
    canvas.drawArc(Rect.fromCircle(center: voice + const Offset(0, -2), radius: 10), 0, pi, false, _pen(_mark, 2.4));

    // Las flechas de la rueda.
    for (final (side, turn) in const [
      (RemoteButton.up, 0.0),
      (RemoteButton.right, pi / 2),
      (RemoteButton.down, pi),
      (RemoteButton.left, 3 * pi / 2),
    ]) {
      canvas.save();
      final place = placeOf(side);
      canvas.translate(place.dx, place.dy);
      canvas.rotate(turn);
      _line(
        canvas,
        const [Offset(-8, 4), Offset(0, -4), Offset(8, 4)],
        color: side == button ? Palette.navy : const Color(0xFF8A90A6),
        width: 4,
      );
      canvas.restore();
    }

    // Atrás.
    final back = placeOf(RemoteButton.back);
    final backPen = _pen(colorOf(RemoteButton.back), 3);
    canvas
      ..drawPath(
        Path()
          ..moveTo(back.dx - 10, back.dy - 5)
          ..lineTo(back.dx + 5, back.dy - 5)
          ..arcToPoint(back + const Offset(5, 9), radius: const Radius.circular(7))
          ..lineTo(back.dx - 6, back.dy + 9),
        backPen,
      )
      ..drawPath(
        Path()
          ..moveTo(back.dx - 5, back.dy - 11)
          ..lineTo(back.dx - 11, back.dy - 5)
          ..lineTo(back.dx - 5, back.dy + 1),
        backPen,
      );

    // Inicio: una casa.
    final home = placeOf(RemoteButton.home);
    canvas.drawPath(
      Path()
        ..moveTo(home.dx - 12, home.dy - 1)
        ..lineTo(home.dx, home.dy - 12)
        ..lineTo(home.dx + 12, home.dy - 1)
        ..lineTo(home.dx + 12, home.dy + 12)
        ..lineTo(home.dx + 4, home.dy + 12)
        ..lineTo(home.dx + 4, home.dy + 3)
        ..lineTo(home.dx - 4, home.dy + 3)
        ..lineTo(home.dx - 4, home.dy + 12)
        ..lineTo(home.dx - 12, home.dy + 12)
        ..close(),
      _pen(colorOf(RemoteButton.home), 3),
    );

    // Reproducir y pausa.
    const play = Offset(183, 339);
    canvas.drawPath(
      Path()
        ..moveTo(play.dx - 11, play.dy - 9)
        ..lineTo(play.dx + 1, play.dy)
        ..lineTo(play.dx - 11, play.dy + 9)
        ..close(),
      _pen(_mark, 2.6),
    );
    _line(canvas, [play + const Offset(6, -9), play + const Offset(6, 9)], width: 2.8);
    _line(canvas, [play + const Offset(12, -9), play + const Offset(12, 9)], width: 2.8);
  }

  static Paint _pen(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width
    ..color = color;

  static void _line(Canvas canvas, List<Offset> points, {Color color = _mark, double width = 3}) {
    canvas.drawPath(Path()..addPolygon(points, false), _pen(color, width));
  }

  static void _text(Canvas canvas, String text, Offset center, Color color, double size) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: 'Roboto', fontSize: size, height: 1, fontWeight: FontWeight.w700, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
    painter.dispose();
  }

  @override
  bool shouldRepaint(RemotePainter other) => other.button != button || other.glow != glow || other.isHeld != isHeld;
}
