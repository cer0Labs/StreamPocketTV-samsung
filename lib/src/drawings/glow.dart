import 'package:flutter/material.dart';

/// El latido de lo que hay que mirar en un dibujo: late unas pocas veces y se queda quieto, porque lo que no para de moverse
/// distrae. Con las animaciones del móvil quitadas, no late.
class Glow extends StatefulWidget {
  const Glow({super.key, required this.builder, this.beats = 4, this.time = const Duration(milliseconds: 1500)});

  /// Dibuja con el momento del latido, de 0 a 1.
  final Widget Function(BuildContext context, double glow) builder;

  /// Cuántas veces late. Con 0, no para.
  final int beats;
  final Duration time;

  /// El momento en el que se queda: el halo se ve entero.
  static const rest = 0.35;

  @override
  State<Glow> createState() => _GlowState();
}

class _GlowState extends State<Glow> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: widget.time);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller
        ..stop()
        ..value = Glow.rest;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _start().ignore();
    }
  }

  Future<void> _start() async {
    try {
      if (widget.beats == 0) {
        await _controller.repeat();
        return;
      }
      for (var i = 0; i < widget.beats; i++) {
        await _controller.forward(from: 0).orCancel;
      }
      await _controller.animateTo(Glow.rest, duration: const Duration(milliseconds: 300)).orCancel;
    } on TickerCanceled {
      // Se ha cambiado de pantalla.
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _controller, builder: (context, _) => widget.builder(context, _controller.value));
}
