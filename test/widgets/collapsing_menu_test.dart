import 'package:academyhub_mobile/widgets/custom_bottom_menu.dart';
import 'package:academyhub_mobile/widgets/kit/collapsing_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lista de alunos com o menu do app por cima, como em Participantes.
class _Screen extends StatefulWidget {
  final int count;
  final bool enabled;
  final CollapsingMenuController menu;
  final ScrollController scroll;
  const _Screen(this.count, this.menu, this.scroll, {this.enabled = true});

  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> {
  int tab = 1;

  @override
  Widget build(BuildContext context) => Stack(children: [
        CollapseMenuOnScroll(
          controller: widget.menu,
          enabled: widget.enabled,
          child: ListView.builder(
            controller: widget.scroll,
            itemCount: widget.count,
            itemExtent: 80,
            itemBuilder: (_, i) => Text('Aluno $i'),
          ),
        ),
        CustomSpeedDialMenu(
          currentIndex: tab,
          visibility: widget.menu,
          onTabSelected: (index) {
            // O mesmo que o painel do app faz ao trocar de aba.
            widget.menu.show();
            setState(() => tab = index);
          },
          onNavigateToStaff: () {},
          onNavigateToAttendance: () {},
        ),
      ]);
}

void main() {
  late CollapsingMenuController menu;
  late ScrollController scroll;
  late List<bool> changes;

  setUp(() {
    menu = CollapsingMenuController();
    scroll = ScrollController();
    changes = [];
    menu.addListener(() => changes.add(menu.value));
  });

  Future<void> open(WidgetTester tester,
      {int count = 500, bool enabled = true, bool screenReader = false}) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ScreenUtilInit(
      designSize: const Size(360, 800),
      builder: (_, __) => MaterialApp(
        builder: (context, child) => MediaQuery(
          // A fonte dos testes é mais larga que a do app.
          data: MediaQuery.of(context).copyWith(
              accessibleNavigation: screenReader,
              textScaler: const TextScaler.linear(.6)),
          child: child!,
        ),
        home: Scaffold(body: _Screen(count, menu, scroll, enabled: enabled)),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// Encosta o dedo e sobe o bastante para o arrasto ser reconhecido. A
  /// contagem para esconder começa do zero no próximo movimento para baixo.
  Future<TestGesture> grab(WidgetTester tester) async {
    final finger = await tester.startGesture(const Offset(180, 400));
    await finger.moveBy(const Offset(0, kDragSlopDefault));
    await tester.pump();
    return finger;
  }

  /// Move em passos de 2 px, como um dedo de verdade.
  Future<void> slide(
      WidgetTester tester, TestGesture finger, double pixels) async {
    for (var i = 0; i < pixels.abs() / 2; i++) {
      await finger.moveBy(Offset(0, pixels > 0 ? -2 : 2));
      await tester.pump(const Duration(milliseconds: 8));
    }
  }

  Finder bar() => find.text('Participantes');
  double barTop(WidgetTester tester) => tester.getTopLeft(bar()).dy;

  Future<void> goTo(WidgetTester tester, double pixels) async {
    scroll.jumpTo(pixels);
    await tester.pumpAndSettle();
  }

  testWidgets('arrasto de 10 px não muda nada', (tester) async {
    await open(tester);
    await goTo(tester, 1000);
    final finger = await tester.startGesture(const Offset(180, 400));
    await slide(tester, finger, 10);
    await finger.up();
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
  });

  testWidgets('24 px descendo esconde e 12 px subindo mostra', (tester) async {
    await open(tester);
    await goTo(tester, 1000);
    final finger = await grab(tester);
    await slide(tester, finger, 22);
    expect(menu.value, isTrue);
    await slide(tester, finger, 2);
    expect(menu.value, isFalse);
    await slide(tester, finger, -10);
    expect(menu.value, isFalse);
    await slide(tester, finger, -2);
    expect(menu.value, isTrue);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('o menu sai inteiro da tela, não recebe toque e a lista não muda',
      (tester) async {
    await open(tester);
    await goTo(tester, 1000);
    final before = barTop(tester);
    final end = scroll.position.maxScrollExtent;
    final finger = await grab(tester);
    await slide(tester, finger, 40);
    await tester.pumpAndSettle();
    expect(barTop(tester), greaterThan(800));
    expect(bar().hitTestable(), findsNothing);
    expect(scroll.position.maxScrollExtent, end);
    expect(scroll.position.viewportDimension, 800);
    await slide(tester, finger, -12);
    await tester.pumpAndSettle();
    expect(barTop(tester), before);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('pequenos arrastos alternados não fazem piscar', (tester) async {
    await open(tester);
    await goTo(tester, 1000);
    final finger = await grab(tester);
    for (var i = 0; i < 20; i++) {
      await slide(tester, finger, i.isEven ? 10 : -10);
    }
    expect(changes, isEmpty);
    // Escondido, a mesma tremida também não o traz de volta.
    await slide(tester, finger, 30);
    expect(changes, [false]);
    for (var i = 0; i < 20; i++) {
      await slide(tester, finger, i.isEven ? -10 : 10);
    }
    expect(changes, [false]);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('mudar de direção no meio continua de onde está', (tester) async {
    await open(tester);
    await goTo(tester, 1000);
    final top = barTop(tester);
    final finger = await grab(tester);
    await slide(tester, finger, 24);
    await tester.pump(const Duration(milliseconds: 60));
    final half = barTop(tester);
    expect(half, greaterThan(top));
    expect(half, lessThan(800));
    menu.show();
    await tester.pump();
    expect(barTop(tester), closeTo(half, .01));
    await finger.up();
    await tester.pumpAndSettle();
    expect(barTop(tester), top);
  });

  testWidgets('perto do topo e no topo fica sempre visível', (tester) async {
    await open(tester);
    final finger = await grab(tester);
    await slide(tester, finger, 60);
    expect(menu.value, isTrue, reason: 'ainda a menos de 80 px do topo');
    await slide(tester, finger, 40);
    expect(menu.value, isFalse);
    await finger.up();
    await tester.pumpAndSettle();
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(menu.value, isTrue);
  });

  testWidgets('rolagem feita pelo código não esconde', (tester) async {
    await open(tester);
    scroll.animateTo(3000,
        duration: const Duration(milliseconds: 300), curve: Curves.linear);
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
  });

  testWidgets('no fim da lista volta depois que a rolagem para',
      (tester) async {
    await open(tester, count: 30);
    await tester.fling(find.byType(ListView), const Offset(0, -600), 6000);
    await tester.pump(const Duration(milliseconds: 50));
    expect(menu.value, isFalse);
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, scroll.position.maxScrollExtent);
    expect(menu.value, isTrue);
  });

  testWidgets('lista que cabe na tela não recolhe', (tester) async {
    await open(tester, count: 3);
    await tester.fling(find.byType(ListView), const Offset(0, -300), 3000);
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
  });

  testWidgets('trocar de aba do app traz o menu de volta', (tester) async {
    await open(tester);
    await goTo(tester, 1000);
    final finger = await grab(tester);
    await slide(tester, finger, 40);
    await finger.up();
    await tester.pumpAndSettle();
    expect(menu.value, isFalse);
    tester
        .widget<CustomSpeedDialMenu>(find.byType(CustomSpeedDialMenu))
        .onTabSelected(2);
    await tester.pumpAndSettle();
    expect(bar().hitTestable(), findsOneWidget);
  });

  testWidgets('menu central aberto nunca se recolhe', (tester) async {
    await open(tester);
    final before = barTop(tester);
    await tester.tapAt(const Offset(180, 740));
    await tester.pumpAndSettle();
    menu.hide();
    await tester.pumpAndSettle();
    expect(barTop(tester), before);
  });

  testWidgets('com leitor de tela o menu fica sempre visível', (tester) async {
    await open(tester, screenReader: true);
    await goTo(tester, 1000);
    final finger = await grab(tester);
    await slide(tester, finger, 60);
    await finger.up();
    await tester.pumpAndSettle();
    expect(bar().hitTestable(), findsOneWidget);
  });

  testWidgets('carregando, vazio ou erro mostram o menu', (tester) async {
    await open(tester);
    await goTo(tester, 1000);
    final finger = await grab(tester);
    await slide(tester, finger, 40);
    await finger.up();
    await tester.pumpAndSettle();
    expect(menu.value, isFalse);
    await open(tester, enabled: false);
    expect(menu.value, isTrue);
  });
}
