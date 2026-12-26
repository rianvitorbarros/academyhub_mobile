import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Medidas da troca de abas, num lugar só para ajustar.
abstract final class TabMotion {
  static const duration = Duration(milliseconds: 220);

  /// Quanto o conteúdo novo anda até o lugar.
  static const slide = 16.0;

  /// Arrasto mínimo para trocar de aba sem embalo.
  static const swipeDistance = 72.0;

  /// Velocidade que troca de aba mesmo num arrasto curto.
  static const swipeVelocity = 360.0;

  /// Faixa das bordas reservada ao gesto de voltar do Android.
  static const backGestureEdge = 28.0;
}

/// Conteúdo das abas. Cada aba é criada na primeira visita e continua viva, com
/// posição, filtros e seleção; só a escolhida aparece.
///
/// A aba nova aparece de uma vez por cima da anterior, vinda do lado dela, sem
/// passar por um instante vazio. Um
/// toque durante a animação vai direto para a última aba escolhida.
class TabPanels extends StatefulWidget {
  final TabController controller;
  final List<Widget> children;
  const TabPanels(
      {super.key, required this.controller, required this.children});

  @override
  State<TabPanels> createState() => _TabPanelsState();
}

class _TabPanelsState extends State<TabPanels>
    with SingleTickerProviderStateMixin {
  late final _entrance =
      AnimationController(vsync: this, duration: TabMotion.duration, value: 1);
  late final _curve =
      CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic);
  late int _index = widget.controller.index;
  late final Set<int> _visited = {_index};

  /// 1 quando a aba nova está à direita da anterior, -1 quando à esquerda.
  int _side = 1;

  /// Aba que fica por baixo até a nova terminar de aparecer.
  int? _leaving;
  double _dragged = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTab);
    _entrance.addStatusListener((status) {
      if (status == AnimationStatus.completed && _leaving != null) {
        setState(() => _leaving = null);
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTab);
    _curve.dispose();
    _entrance.dispose();
    super.dispose();
  }

  void _onTab() {
    final index = widget.controller.index;
    if (index == _index) return;
    final reduced = reduceMotion(context);
    setState(() {
      _side = index > _index ? 1 : -1;
      _leaving = reduced ? null : _index;
      _index = index;
      _visited.add(index);
    });
    reduced ? _entrance.value = 1 : _entrance.forward(from: 0);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    final velocity = details.primaryVelocity ?? 0;
    final fast = velocity.abs() > TabMotion.swipeVelocity &&
        velocity.sign == _dragged.sign;
    if (!fast && _dragged.abs() < TabMotion.swipeDistance) return;
    final target = _index + (_dragged < 0 ? 1 : -1);
    if (target < 0 || target >= widget.children.length) return;
    widget.controller.animateTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final background = AppColors.of(context).background;
    // A escolhida é pintada por último, por cima da que está saindo.
    final order = [
      for (var i = 0; i < widget.children.length; i++)
        if (i != _index && _visited.contains(i)) i,
      _index,
    ];
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // Onde o dedo encostou, e não onde o arrasto foi reconhecido.
      onHorizontalDragDown: (details) {
        final x = details.globalPosition.dx;
        final width = MediaQuery.sizeOf(context).width;
        _dragging = x > TabMotion.backGestureEdge &&
            x < width - TabMotion.backGestureEdge;
        _dragged = 0;
      },
      onHorizontalDragUpdate: (details) => _dragged += details.delta.dx,
      onHorizontalDragCancel: () => _dragging = false,
      onHorizontalDragEnd: _onDragEnd,
      child: ClipRect(
        child: Stack(fit: StackFit.expand, children: [
          for (final index in order)
            Offstage(
              key: ValueKey(index),
              offstage: index != _index && index != _leaving,
              child: TickerMode(
                enabled: index == _index,
                child: IgnorePointer(
                  ignoring: index != _index,
                  child: ExcludeSemantics(
                    excluding: index != _index,
                    child: AnimatedBuilder(
                      animation: _curve,
                      builder: (context, child) {
                        final progress = index == _index ? _curve.value : 1.0;
                        return Opacity(
                          opacity: progress,
                          child: ColoredBox(
                            color: background,
                            child: Transform.translate(
                              offset: Offset(
                                  _side * TabMotion.slide * (1 - progress), 0),
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: RepaintBoundary(child: widget.children[index]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
