import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../screens.dart';
import '../theme.dart';

/// Lo que crece la letra como mucho. Aquí ya es vez y media la normal, así que con esto se lee más grande que en cualquier otra app
/// con el ajuste al máximo; con más, no cabrían ni el dibujo ni los botones.
const _mostGrowth = 1.5;

/// Una pantalla de la guía. Todas son iguales: qué hay que hacer, el dibujo, un par de frases y uno o dos botones enormes.
class StepPage extends StatelessWidget {
  const StepPage({
    super.key,
    required this.title,
    required this.body,
    required this.turn,
    required this.turnText,
    required this.bar,
    required this.moreText,
    this.phase,
    this.phaseText = '',
    this.drawing,
    this.drawingShape = 0.7,
    this.isDrawingExtra = false,
    this.extra,
    this.buttons = const [],
  });

  final String title;
  final String body;
  final Turn turn;

  /// «Mira la tele», «Espera un momento». Vacío, no sale.
  final String turnText;

  /// La barra de arriba: atrás, escuchar y ayuda.
  final Widget bar;

  /// Lo que dice la flecha que sale cuando hay más texto debajo.
  final String moreText;

  /// De 1 a 4, o nulo si no va dentro de los pasos.
  final int? phase;
  final String phaseText;
  final Widget? drawing;

  /// Lo más alto que puede ser el dibujo, comparado con su ancho. Si no cabe, encoge.
  final double drawingShape;

  /// Si se puede pasar sin el dibujo cuando no cabe, porque lo que importa está en [extra].
  final bool isDrawingExtra;

  /// Lo que va entre el texto y los botones: el número grande, una lista de teles…
  final Widget? extra;
  final List<Widget Function(Sizes sizes)> buttons;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: _mostGrowth,
    child: LayoutBuilder(
      builder: (context, space) {
        final sizes = Sizes.forHeight(space.maxHeight);
        // En una tableta o un móvil abierto, el texto no se estira de lado a lado.
        final side = space.maxWidth > 700 ? (space.maxWidth - 620) / 2 : 20.0;
        final buttons = [for (final build in this.buttons) build(sizes)];
        return SafeArea(
          child: Column(
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: bar),
              Expanded(
                child: _MoreBelow(
                  text: moreText,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    child: _content(
                      sizes,
                      width: space.maxWidth - side * 2,
                      isTight: space.maxHeight < 700 || MediaQuery.textScalerOf(context).scale(10) > 13,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(side, buttons.isEmpty ? 0 : 8, side, 14),
                child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: buttons),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _content(Sizes sizes, {required double width, required bool isTight}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 6),
      if (phase case final phase?) ...[_Phase(phase: phase, text: phaseText, isTextShown: !isTight), SizedBox(height: sizes.gap)],
      if (turnText.isNotEmpty) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: _TurnTag(turn: turn, text: turnText),
        ),
        const SizedBox(height: 8),
      ],
      Semantics(
        header: true,
        liveRegion: turn == Turn.wait,
        child: Text(title, style: sizes.titleStyle),
      ),
      if (drawing case final drawing?)
        Flexible(
          child: _Shrinks(
            least: isDrawingExtra ? 0 : 140 + sizes.gap,
            most: width * drawingShape + sizes.gap,
            child: Padding(
              padding: EdgeInsets.only(top: sizes.gap),
              child: drawing,
            ),
          ),
        ),
      if (body.isNotEmpty) ...[SizedBox(height: sizes.gap), Text(body, style: sizes.bodyStyle)],
      if (extra case final extra?) ...[SizedBox(height: sizes.gap), extra],
      const SizedBox(height: 10),
    ],
  );
}

/// Deja bajar por [child] si no cabe, y lo dice con una flecha grande: quien no suele arrastrar la pantalla no se daría cuenta de que hay
/// más.
class _MoreBelow extends StatefulWidget {
  const _MoreBelow({required this.text, required this.child});

  final String text;
  final Widget child;

  @override
  State<_MoreBelow> createState() => _MoreBelowState();
}

class _MoreBelowState extends State<_MoreBelow> {
  final _scroll = ScrollController();
  bool _hasMore = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _measured(ScrollMetrics metrics) {
    final hasMore = metrics.extentAfter > 24;
    if (hasMore != _hasMore) {
      // Puede avisar mientras se está colocando la pantalla: se deja para después.
      scheduleMicrotask(() {
        if (mounted) setState(() => _hasMore = hasMore);
      });
    }
    return false;
  }

  void _goDown() =>
      unawaited(_scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut));

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) => _measured(notification.metrics),
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) => _measured(notification.metrics),
          child: CustomScrollView(
            controller: _scroll,
            slivers: [SliverFillRemaining(hasScrollBody: false, child: widget.child)],
          ),
        ),
      ),
      if (_hasMore)
        Positioned(
          right: 12,
          bottom: 6,
          child: IconButton.filled(
            tooltip: widget.text,
            onPressed: _goDown,
            iconSize: 36,
            style: IconButton.styleFrom(
              backgroundColor: Palette.ink,
              foregroundColor: Colors.white,
              minimumSize: const Size(60, 60),
              side: const BorderSide(color: Colors.white, width: 3),
            ),
            icon: const Icon(Icons.arrow_downward_rounded),
          ),
        ),
    ],
  );
}

/// Le da a [child] el alto que haya, entre [least] y [most]. A quien pregunta cuánto necesita, le dice que [least]: así, si falta sitio,
/// lo que encoge es el dibujo y no el texto. Si queda tan bajo que no se distinguiría nada, no lo enseña.
class _Shrinks extends SingleChildRenderObjectWidget {
  const _Shrinks({required this.least, required this.most, required super.child});

  final double least;
  final double most;

  @override
  _RenderShrinks createRenderObject(BuildContext context) => _RenderShrinks(least, most);

  @override
  void updateRenderObject(BuildContext context, _RenderShrinks renderObject) => renderObject.limit(least, most);
}

class _RenderShrinks extends RenderProxyBox {
  _RenderShrinks(this._least, this._most);

  /// Más bajo que esto, un dibujo no se entiende.
  static const _useful = 110.0;

  double _least;
  double _most;

  void limit(double least, double most) {
    if (least == _least && most == _most) return;
    _least = least;
    _most = most;
    markNeedsLayout();
  }

  Size _sizeIn(BoxConstraints constraints) {
    final height = constraints.constrainHeight(_most < _least ? _least : _most);
    return Size(constraints.maxWidth, height < _useful ? 0 : height);
  }

  @override
  double computeMinIntrinsicHeight(double width) => _least;

  @override
  double computeMaxIntrinsicHeight(double width) => _least;

  @override
  Size computeDryLayout(BoxConstraints constraints) => _sizeIn(constraints);

  @override
  void performLayout() {
    size = _sizeIn(constraints);
    child!.layout(BoxConstraints.tight(size.height == 0 ? Size(size.width, _useful) : size));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.height > 0) super.paint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      size.height > 0 && super.hitTestChildren(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (size.height > 0) super.visitChildrenForSemantics(visitor);
  }
}

/// En qué parte de las cuatro se está: una barra y su nombre.
class _Phase extends StatelessWidget {
  const _Phase({required this.phase, required this.text, required this.isTextShown});

  final int phase;
  final String text;

  /// En un móvil bajo, o con la letra muy grande, el sitio hace falta para otras cosas.
  final bool isTextShown;

  @override
  Widget build(BuildContext context) => Semantics(
    label: isTextShown ? null : text,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 6,
          children: [
            for (var i = 1; i <= 4; i++)
              Expanded(
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(color: i <= phase ? Palette.action : Palette.line, borderRadius: BorderRadius.circular(5)),
                ),
              ),
          ],
        ),
        if (isTextShown) ...[const SizedBox(height: 6), Text(text, style: smallStyle)],
      ],
    ),
  );
}

class _TurnTag extends StatelessWidget {
  const _TurnTag({required this.turn, required this.text});

  final Turn turn;
  final String text;

  @override
  Widget build(BuildContext context) {
    final (color, ink, icon) = turn == Turn.tv
        ? (Palette.ink, Colors.white, Icons.tv_rounded)
        : (Palette.carePaper, Palette.ink, Icons.hourglass_top_rounded);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 24, color: ink),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: smallStyle.copyWith(color: ink, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// El marco oscuro en el que van los dibujos.
class DrawingFrame extends StatelessWidget {
  const DrawingFrame({super.key, required this.label, required this.child});

  /// Lo que se ve, para quien usa un lector de pantalla.
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: label,
    child: ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(colors: [Color(0xFF232A45), Palette.navy], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        alignment: Alignment.center,
        child: child,
      ),
    ),
  );
}
