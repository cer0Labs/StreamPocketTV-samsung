import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// Lo que falta hasta [until], en grande.
class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.until, required this.text});

  final DateTime until;

  /// Escribe el tiempo que queda: «Quedan 0:42».
  final String Function(String time) text;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = Duration(seconds: max(0, widget.until.difference(DateTime.now()).inSeconds));
    final time = '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(color: Palette.carePaper, borderRadius: BorderRadius.circular(20)),
      child: Text(
        widget.text(time),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: Palette.ink, fontFeatures: [FontFeature.tabularFigures()]),
      ),
    );
  }
}
