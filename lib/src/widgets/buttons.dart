import 'package:flutter/material.dart';

import '../theme.dart';

/// El botón grande de cada pantalla. Solo hay uno, y siempre está abajo.
class MainButton extends StatelessWidget {
  const MainButton(this.text, {super.key, required this.sizes, required this.onPressed});

  final String text;
  final Sizes sizes;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      textStyle: sizes.buttonStyle.copyWith(fontSize: sizes.body + 3),
      minimumSize: Size.fromHeight(sizes.main),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    child: _Label(text),
  );
}

/// El otro botón, más discreto.
class SecondButton extends StatelessWidget {
  const SecondButton(this.text, {super.key, required this.sizes, required this.onPressed, this.icon});

  final String text;
  final Sizes sizes;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      textStyle: sizes.buttonStyle,
      foregroundColor: Palette.action,
      backgroundColor: Palette.card,
      side: const BorderSide(color: Palette.action, width: 2),
      minimumSize: Size.fromHeight(sizes.second),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    child: _Label(text, icon: icon),
  );
}

/// Un botón de la barra de arriba: un dibujo con su palabra, siempre en el mismo sitio.
class BarButton extends StatelessWidget {
  const BarButton(this.text, {super.key, required this.icon, required this.onPressed, this.isOn = false});

  final String text;
  final IconData icon;
  final VoidCallback onPressed;
  final bool isOn;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      textStyle: const TextStyle(fontFamily: 'Roboto', fontSize: 18, height: 1.15, fontWeight: FontWeight.w700),
      foregroundColor: isOn ? Colors.white : Palette.action,
      backgroundColor: isOn ? Palette.action : Palette.actionPaper,
      minimumSize: const Size(56, 56),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    child: _Label(text, icon: icon, iconSize: 26),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.icon, this.iconSize = 30});

  final String text;
  final IconData? icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final label = Text(text, textAlign: TextAlign.center);
    final icon = this.icon;
    if (icon == null) return label;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: iconSize),
        const SizedBox(width: 8),
        Flexible(child: label),
      ],
    );
  }
}
