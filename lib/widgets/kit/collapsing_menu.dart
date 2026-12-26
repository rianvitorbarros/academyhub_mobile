import 'package:academyhub_mobile/widgets/kit/app_kit.dart' show reduceMotion;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Limites do recolhimento, em pixels lógicos. Ajuste aqui.
class CollapsingMenuLimits {
  /// Quanto descer, sem mudar de direção, para esconder.
  static const double hideAfter = 24;

  /// Quanto subir, sem mudar de direção, para mostrar.
  static const double showAfter = 12;

  /// Perto do topo o menu não se esconde.
  static const double keepNearTop = 80;

  static const Duration duration = Duration(milliseconds: 200);
  static const Curve curve = Curves.easeInOutCubic;
}

/// Diz se o menu inferior está visível. Só avisa quando isso muda.
class CollapsingMenuController extends ValueNotifier<bool> {
  CollapsingMenuController() : super(true);

  void show() => value = true;
  void hide() => value = false;
}

/// Esconde e mostra o menu conforme o usuário rola a lista que está dentro.
///
/// Só o arrasto e o embalo do usuário contam. A lista não é reconstruída nem
/// muda de tamanho.
class CollapseMenuOnScroll extends StatefulWidget {
  /// Nulo: tela sem menu para recolher.
  final CollapsingMenuController? controller;

  /// Falso em carregando, vazio ou erro: o menu fica visível.
  final bool enabled;
  final Widget child;

  const CollapseMenuOnScroll({
    super.key,
    required this.controller,
    this.enabled = true,
    required this.child,
  });

  @override
  State<CollapseMenuOnScroll> createState() => _CollapseMenuOnScrollState();
}

class _CollapseMenuOnScrollState extends State<CollapseMenuOnScroll> {
  /// Distância na direção atual: positiva descendo a lista, negativa subindo.
  double _distance = 0;

  /// Verdadeiro do primeiro movimento do dedo até a lista parar.
  bool _byUser = false;

  @override
  void didUpdateWidget(CollapseMenuOnScroll old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && old.enabled) {
      // Fora do build: quem ouve o controlador também se reconstrói.
      WidgetsBinding.instance.addPostFrameCallback((_) => _show());
    }
  }

  void _show() {
    _distance = 0;
    widget.controller?.show();
  }

  bool _onScroll(ScrollNotification notice) {
    final menu = widget.controller;
    // Lista dentro da lista e filtros que rolam para o lado não contam.
    if (menu == null ||
        notice.depth != 0 ||
        notice.metrics.axis != Axis.vertical) {
      return false;
    }
    if (!widget.enabled || MediaQuery.accessibleNavigationOf(context)) {
      _show();
      return false;
    }
    final metrics = notice.metrics;
    switch (notice) {
      case ScrollStartNotification(:final dragDetails):
        // Cada toque começa do zero.
        if (dragDetails != null) _distance = 0;
      case UserScrollNotification(:final direction):
        _byUser = direction != ScrollDirection.idle;
      case ScrollUpdateNotification(:final scrollDelta):
        _move(menu, metrics, scrollDelta ?? 0);
      case ScrollEndNotification():
        _distance = 0;
        final atEnd = metrics.pixels >= metrics.maxScrollExtent - 1;
        if (atEnd || metrics.pixels <= 0) menu.show();
      default:
    }
    return false;
  }

  void _move(
      CollapsingMenuController menu, ScrollMetrics metrics, double delta) {
    // Tira o trecho elástico: só conta o que andou dentro da lista.
    double inside(double pixels) =>
        clampDouble(pixels, metrics.minScrollExtent, metrics.maxScrollExtent);
    final now = inside(metrics.pixels);
    final moved = now - inside(metrics.pixels - delta);
    if (now <= metrics.minScrollExtent) return _show();
    if (!_byUser || moved == 0) return;
    if (moved.sign != _distance.sign) _distance = 0;
    _distance += moved;
    if (_distance >= CollapsingMenuLimits.hideAfter &&
        now > CollapsingMenuLimits.keepNearTop) {
      menu.hide();
    } else if (_distance <= -CollapsingMenuLimits.showAfter) {
      menu.show();
    }
  }

  bool _onMetrics(ScrollMetricsNotification notice) {
    if (notice.depth == 0 &&
        notice.metrics.axis == Axis.vertical &&
        notice.metrics.maxScrollExtent <= 0) {
      _show();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetrics,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
      );
}

/// Desliza [child] para baixo, até sair da tela, quando o menu está escondido.
/// Escondido, não recebe toque nem foco do leitor de tela.
class CollapsingMenuSlide extends StatefulWidget {
  final CollapsingMenuController? controller;

  /// Menu central aberto: nunca se recolhe.
  final bool pinned;

  /// Quanto descer para sumir por completo.
  final double distance;
  final Widget child;

  const CollapsingMenuSlide({
    super.key,
    required this.controller,
    this.pinned = false,
    required this.distance,
    required this.child,
  });

  @override
  State<CollapsingMenuSlide> createState() => _CollapsingMenuSlideState();
}

class _CollapsingMenuSlideState extends State<CollapsingMenuSlide>
    with SingleTickerProviderStateMixin {
  /// 0 inteiro na tela, 1 inteiro fora.
  late final _hidden =
      AnimationController(vsync: this, duration: CollapsingMenuLimits.duration);
  late final _curve =
      CurvedAnimation(parent: _hidden, curve: CollapsingMenuLimits.curve);

  bool get _visible =>
      widget.pinned ||
      (widget.controller?.value ?? true) ||
      MediaQuery.accessibleNavigationOf(context);

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_follow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(CollapsingMenuSlide old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_follow);
      widget.controller?.addListener(_follow);
    }
    _follow();
  }

  void _follow() {
    final target = _visible ? 0.0 : 1.0;
    if (reduceMotion(context)) {
      _hidden.value = target;
    } else if (target == 0) {
      // Mudou no meio do caminho: volta de onde está.
      if (_hidden.value > 0) _hidden.reverse();
    } else if (_hidden.value < 1) {
      _hidden.forward();
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_follow);
    _curve.dispose();
    _hidden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _hidden,
        child: RepaintBoundary(child: widget.child),
        builder: (_, child) => IgnorePointer(
          ignoring: !_visible,
          child: ExcludeSemantics(
            excluding: _hidden.isCompleted,
            child: Transform.translate(
                offset: Offset(0, widget.distance * _curve.value),
                child: child),
          ),
        ),
      );
}
