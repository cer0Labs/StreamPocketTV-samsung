import 'package:flutter/material.dart';
import 'package:samsung_tv/samsung_tv.dart';

import '../copy.dart';
import '../drawings/tv.dart';
import '../drawings/tv_screens.dart';
import '../guide.dart';
import '../theme.dart';

/// Una tele encontrada, con su nombre en grande. Se toca entera.
class TvCard extends StatelessWidget {
  const TvCard({super.key, required this.tv, required this.copy, this.onPressed});

  final TvInfo tv;
  final Copy copy;

  /// Nulo si solo se enseña.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // Lo único del modelo que se puede comprobar mirando la tele es el tamaño: UE43BU8000 es de 43 pulgadas.
    final inches = RegExp(r'^[A-Z]{2}(\d{2,3})').firstMatch(tv.model)?.group(1);
    return _Card(
      onPressed: onPressed,
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(gradient: Palette.brand, borderRadius: BorderRadius.circular(20)),
            child: const Icon(Icons.tv_rounded, size: 46, color: Palette.navy),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tv.name.isEmpty ? copy.fixed('unknownTv') : tv.name,
                  style: const TextStyle(fontSize: 25, height: 1.15, fontWeight: FontWeight.w700, color: Palette.ink),
                ),
                if (inches != null) ...[
                  const SizedBox(height: 4),
                  Text(copy.fixed('inches', {'inches': inches}), style: smallStyle),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Uno de los tres dibujos de la pantalla de inicio de la tele, para elegir el que más se parezca.
class HomeCard extends StatelessWidget {
  const HomeCard({super.key, required this.kind, required this.copy, required this.onPressed});

  final HomeKind kind;
  final Copy copy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _Card(
    onPressed: onPressed,
    child: Row(
      children: [
        SizedBox(
          width: 148,
          height: 92,
          child: ExcludeSemantics(
            child: TvSet(
              child: HomeScreen(kind: kind, apps: copy.tv('apps'), forYou: copy.tv('forYou'), live: copy.tv('live'), glow: 0.35),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            copy.fixed(switch (kind) {
              HomeKind.words => 'whichWords',
              HomeKind.icons => 'whichIcons',
              HomeKind.tile => 'whichTile',
            }),
            style: const TextStyle(fontSize: 21, height: 1.2, fontWeight: FontWeight.w700, color: Palette.ink),
          ),
        ),
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.onPressed});

  final Widget child;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onPressed != null,
    child: Material(
      color: Palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: onPressed == null ? Palette.line : Palette.action, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      ),
    ),
  );
}
