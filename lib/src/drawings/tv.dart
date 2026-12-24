import 'package:flutter/material.dart';

import '../theme.dart';

/// Lo que mide por dentro la pantalla de la tele dibujada. Todo lo que se pone en ella se escribe para este tamaño.
const tvSize = Size(480, 270);

/// Una tele con [child] en la pantalla. Se adapta al ancho que haya.
class TvSet extends StatelessWidget {
  const TvSet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => FittedBox(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: const Color(0xFF05070C),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF4B5061), width: 2),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 24, offset: Offset(0, 10))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox.fromSize(
              size: tvSize,
              // La letra del móvil no cambia la de la tele.
              child: MediaQuery.withNoTextScaling(child: child),
            ),
          ),
        ),
        const SizedBox(width: 170, height: 12, child: ColoredBox(color: Color(0xFF3A3E4B))),
        Container(
          width: 250,
          height: 7,
          decoration: BoxDecoration(color: const Color(0xFF4B5061), borderRadius: BorderRadius.circular(4)),
        ),
      ],
    ),
  );
}

/// El marco que rodea lo que hay que elegir en la tele. [glow], de 0 a 1, es el momento de su latido.
class Spotlight extends StatelessWidget {
  const Spotlight({super.key, required this.glow, required this.child, this.radius = 10, this.isOn = true});

  final double glow;
  final double radius;
  final bool isOn;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isOn) return child;
    final pulse = 1 - (glow * 2 - 1).abs();
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Palette.mint, width: 4),
        boxShadow: [
          BoxShadow(
            color: Palette.mint.withValues(alpha: 0.25 + pulse * 0.45),
            blurRadius: 10 + pulse * 14,
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// La letra de las pantallas de la tele.
TextStyle tvText(double size, {Color color = Colors.white, FontWeight weight = FontWeight.w700}) =>
    TextStyle(fontFamily: 'Roboto', fontSize: size, height: 1.15, color: color, fontWeight: weight, decoration: TextDecoration.none);

/// La tele apagada.
class BlackScreen extends StatelessWidget {
  const BlackScreen({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black);
}
