import 'package:flutter/material.dart';

import '../theme.dart';

/// Las cuatro partes del número, en fila y en grande, como las cuatro casillas de la tele.
class NumberBoxes extends StatelessWidget {
  const NumberBoxes({super.key, required this.parts, this.lit, this.wrong = const [false, false, false, false], this.title});

  final List<String> parts;

  /// La que toca escribir.
  final int? lit;

  /// Las que están mal.
  final List<bool> wrong;
  final String? title;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${title ?? ''} ${parts.map((part) => part.split('').join(' ')).join(', ')}',
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title case final title?)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(title, style: smallStyle),
            ),
          // Los números no se parten nunca en dos líneas: si no caben, encogen.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Row(
              children: [
                for (final (index, part) in parts.indexed) ...[
                  if (index > 0)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 3),
                      child: Text('.', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
                    ),
                  Expanded(child: _box(index, part)),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _box(int index, String part) {
    final isLit = index == lit;
    return Container(
      height: 62,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: wrong[index]
            ? Palette.carePaper
            : isLit
            ? Palette.action
            : Palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isLit ? Palette.action : (wrong[index] ? Palette.ink : Palette.line), width: wrong[index] ? 3 : 2),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          part,
          style: TextStyle(fontSize: 34, height: 1, fontWeight: FontWeight.w700, color: isLit ? Colors.white : Palette.ink),
        ),
      ),
    );
  }
}
