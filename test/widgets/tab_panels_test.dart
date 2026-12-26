import 'package:academyhub_mobile/widgets/kit/tab_panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counter extends StatefulWidget {
  final String name;
  const _Counter(this.name);
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => ListView(children: [
        TextButton(
            onPressed: () => setState(() => taps++),
            child: Text('${widget.name} $taps')),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < 20; i++)
                SizedBox(width: 90, child: Text('Filtro ${widget.name} $i')),
            ],
          ),
        ),
        for (var i = 0; i < 40; i++)
          SizedBox(height: 60, child: Text('Linha ${widget.name} $i')),
      ]);
}

void main() {
  late TabController tabs;

  Future<void> open(WidgetTester tester, {bool reduced = false}) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tabs = TabController(
        length: 5, vsync: tester, animationDuration: TabMotion.duration);
    addTearDown(tabs.dispose);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!),
      home: Scaffold(
        body: TabPanels(controller: tabs, children: [
          for (final name in ['A', 'B', 'C', 'D', 'E']) _Counter(name),
        ]),
      ),
    ));
  }

  double left(WidgetTester tester, String name) =>
      tester.getTopLeft(find.text('Linha $name 0')).dx;

  testWidgets('a aba entra do lado dela, em até 16 px e 250 ms',
      (tester) async {
    await open(tester);
    tabs.animateTo(1);
    await tester.pump();
    expect(left(tester, 'B'), closeTo(16, .1));
    // A anterior fica por baixo: não há instante vazio.
    expect(find.text('Linha A 0'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(left(tester, 'B'), inExclusiveRange(0, 16));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(left(tester, 'B'), 0);
    expect(find.text('Linha A 0'), findsNothing);
    tabs.animateTo(0);
    await tester.pump();
    expect(left(tester, 'A'), closeTo(-16, .1));
    await tester.pumpAndSettle();
  });

  testWidgets('toques rápidos vão direto para a última aba', (tester) async {
    await open(tester);
    tabs.animateTo(1);
    await tester.pump(const Duration(milliseconds: 40));
    tabs.animateTo(3);
    await tester.pump(const Duration(milliseconds: 40));
    tabs.animateTo(4);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(left(tester, 'E'), 0);
    expect(find.text('Linha D 0'), findsNothing);
  });

  testWidgets('cada aba guarda posição e estado', (tester) async {
    await open(tester);
    await tester.tap(find.text('A 0'));
    await tester.pump();
    await tester.drag(find.text('Linha A 5'), const Offset(0, -30));
    await tester.pumpAndSettle();
    final y = tester.getTopLeft(find.text('Linha A 5')).dy;
    tabs.animateTo(2);
    await tester.pumpAndSettle();
    tabs.animateTo(0);
    await tester.pumpAndSettle();
    expect(find.text('A 1'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Linha A 5')).dy, y);
  });

  testWidgets('arrastar para o lado troca; curto, no filtro ou na borda não',
      (tester) async {
    await open(tester);
    Future<void> drag(Offset from, double dx) async {
      final finger = await tester.startGesture(from);
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(Offset(dx / 10, 0));
        await tester.pump(const Duration(milliseconds: 60));
      }
      await finger.up();
      await tester.pumpAndSettle();
    }

    await drag(const Offset(200, 400), -60);
    expect(tabs.index, 0, reason: 'arrasto curto');
    await drag(tester.getCenter(find.text('Filtro A 2')), -150);
    expect(tabs.index, 0, reason: 'filtro horizontal rola sozinho');
    await drag(const Offset(300, 400), -150);
    expect(tabs.index, 1);
    await drag(const Offset(10, 400), 200);
    expect(tabs.index, 1, reason: 'borda é do gesto de voltar');
    await drag(const Offset(60, 400), 150);
    expect(tabs.index, 0);
  });

  testWidgets('com animações reduzidas troca sem deslocamento', (tester) async {
    await open(tester, reduced: true);
    tabs.animateTo(1);
    await tester.pump();
    expect(left(tester, 'B'), 0);
    await tester.pumpAndSettle();
  });
}
